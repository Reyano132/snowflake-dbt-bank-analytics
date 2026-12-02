"""
Turn the Berka (PKDD'99 Czech bank) dataset into incremental extracts, as if the bank's core
system sent us a file drop every quarter.

    data/raw/*.asc|*.csv   ->   data/batches/batch_000/ ... batch_008/   + manifest.json

* batch_000 = full history up to 1996-12-31 (the "initial load")
* batch_001..008 = one per quarter, 1997Q1 .. 1998Q4
* Each file is a clean, comma-separated CSV with a header and two lineage columns:
  batch_id and extracted_at (the cut-off date of the extract).
* Dates are kept in the source's YYMMDD format: decoding them is dbt's job.

Simulated part (documented in the README): the source only has each loan's FINAL status.
To give the dbt snapshot real history, every batch re-sends all loans granted so far with
the status they would have had at that cut-off:
    A (finished, paid)      -> C (running, OK) until the loan's end date, then A
    B (finished, unpaid)    -> C, then D (running, in debt) from half-way, then B at the end
    D (running, in debt)    -> C for the first half of the loan (max 12 months), then D
    C (running, OK)         -> C
The last batch always carries the true final status.

Usage:
    python scripts/prepare_batches.py                    # reads data/raw, writes data/batches
    python scripts/prepare_batches.py --raw <dir> --out <dir>
"""
from __future__ import annotations

import argparse
import csv
import json
import shutil
from datetime import date
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]

# source file stem -> (output name, column names in source order)
TABLES = {
    "district": ("district", [
        "district_id", "district_name", "region", "inhabitants", "munis_lt_500",
        "munis_500_1999", "munis_2000_9999", "munis_ge_10000", "n_cities", "urban_ratio",
        "avg_salary", "unemployment_rate_95", "unemployment_rate_96",
        "entrepreneurs_per_1000", "crimes_95", "crimes_96",
    ]),
    "client": ("client", ["client_id", "birth_number", "district_id"]),
    "account": ("account", ["account_id", "district_id", "frequency", "opened_on"]),
    "disp": ("disp", ["disp_id", "client_id", "account_id", "disp_type"]),
    "card": ("card", ["card_id", "disp_id", "card_type", "issued_on"]),
    "loan": ("loan", ["loan_id", "account_id", "granted_on", "amount", "duration", "payments", "status"]),
    "order": ("standing_order", ["order_id", "account_id", "bank_to", "account_to", "amount", "k_symbol"]),
    "trans": ("trans", [
        "trans_id", "account_id", "trans_date", "trans_type", "operation", "amount", "balance",
        "k_symbol", "partner_bank", "partner_account",
    ]),
}

INITIAL_CUTOFF = date(1996, 12, 31)
QUARTER_ENDS = [date(1997, 3, 31), date(1997, 6, 30), date(1997, 9, 30), date(1997, 12, 31),
                date(1998, 3, 31), date(1998, 6, 30), date(1998, 9, 30), date(1998, 12, 31)]
CUTOFFS = [INITIAL_CUTOFF] + QUARTER_ENDS


# ------------------------------------------------------------------------------ reading
def find_file(raw: Path, stem: str) -> Path:
    for ext in (".asc", ".csv", ".txt"):
        p = raw / f"{stem}{ext}"
        if p.exists():
            return p
    raise FileNotFoundError(f"Could not find {stem}.asc/.csv in {raw}. Download the Berka dataset first.")


def read_table(raw: Path, stem: str) -> pd.DataFrame:
    path = find_file(raw, stem)
    first_line = path.open(encoding="latin-1").readline()
    sep = ";" if first_line.count(";") >= first_line.count(",") else ","
    df = pd.read_csv(path, sep=sep, dtype=str, keep_default_na=False, encoding="latin-1")
    expected = TABLES[stem][1]
    # drop pandas' index column if a Kaggle export added one
    df = df.loc[:, [c for c in df.columns if not str(c).lower().startswith("unnamed")]]
    if len(df.columns) != len(expected):
        raise ValueError(f"{path.name}: expected {len(expected)} columns, found {len(df.columns)}: {list(df.columns)}")
    df.columns = expected  # rename by position: works for A1..A16 and for already-named exports
    return df.apply(lambda s: s.str.strip())


def to_yymmdd(value: str) -> str:
    """Normalise any date-ish value to the source's YYMMDD (e.g. '930101', '1993-01-01', '930101 00:00:00')."""
    v = (value or "").strip()
    if not v:
        return ""
    if "-" in v[:10]:                       # ISO date from some re-exports
        return v[2:4] + v[5:7] + v[8:10]
    return v.split(" ")[0].split(".")[0].zfill(6)[:6]


def parse_yymmdd(v: str) -> date:
    yy, mm, dd = int(v[:2]), int(v[2:4]), int(v[4:6])
    return date(1900 + yy, mm, dd)


# ------------------------------------------------------------------------------ batching
def batch_of(d: date) -> int:
    for i, cutoff in enumerate(CUTOFFS):
        if d <= cutoff:
            return i
    return len(CUTOFFS) - 1


def add_months(d: date, months: int) -> date:
    m = d.month - 1 + months
    y = d.year + m // 12
    m = m % 12 + 1
    return date(y, m, min(d.day, 28))


def loan_status_at(final: str, granted: date, duration_months: int, cutoff: date, is_last: bool) -> str:
    if is_last:
        return final
    end = add_months(granted, duration_months)
    half = add_months(granted, max(1, duration_months // 2))
    if final == "A":
        return "A" if cutoff >= end else "C"
    if final == "B":
        if cutoff >= end:
            return "B"
        return "D" if cutoff >= half else "C"
    if final == "D":
        trouble = add_months(granted, min(12, max(1, duration_months // 2)))
        return "D" if cutoff >= trouble else "C"
    return final  # C


def write_csv(df: pd.DataFrame, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    df.to_csv(path, index=False, quoting=csv.QUOTE_MINIMAL, lineterminator="\n")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", type=Path, default=ROOT / "data" / "raw")
    ap.add_argument("--out", type=Path, default=ROOT / "data" / "batches")
    args = ap.parse_args()

    t = {stem: read_table(args.raw, stem) for stem in TABLES}

    # normalise dates to YYMMDD
    t["account"]["opened_on"] = t["account"]["opened_on"].map(to_yymmdd)
    t["card"]["issued_on"] = t["card"]["issued_on"].map(to_yymmdd)
    t["loan"]["granted_on"] = t["loan"]["granted_on"].map(to_yymmdd)
    t["trans"]["trans_date"] = t["trans"]["trans_date"].map(to_yymmdd)

    # batch assignment
    acc = t["account"]
    acc["_batch"] = acc["opened_on"].map(lambda v: batch_of(parse_yymmdd(v)))
    acc_batch = dict(zip(acc["account_id"], acc["_batch"]))

    disp = t["disp"]
    disp["_batch"] = disp["account_id"].map(acc_batch).fillna(0).astype(int)
    disp_batch = dict(zip(disp["disp_id"], disp["_batch"]))

    cli = t["client"]
    first_disp = disp.groupby("client_id")["_batch"].min()
    cli["_batch"] = cli["client_id"].map(first_disp).fillna(0).astype(int)

    card = t["card"]
    card["_batch"] = [
        max(batch_of(parse_yymmdd(v)), disp_batch.get(d, 0))
        for v, d in zip(card["issued_on"], card["disp_id"])
    ]

    order = t["order"]
    order["_batch"] = order["account_id"].map(acc_batch).fillna(0).astype(int)

    trans = t["trans"]
    trans["_batch"] = trans["trans_date"].map(lambda v: batch_of(parse_yymmdd(v)))

    t["district"]["_batch"] = 0

    loan = t["loan"]
    loan["_granted"] = loan["granted_on"].map(parse_yymmdd)

    if args.out.exists():
        shutil.rmtree(args.out)
    manifest = []
    last = len(CUTOFFS) - 1
    for b, cutoff in enumerate(CUTOFFS):
        folder = args.out / f"batch_{b:03d}"
        extracted_at = cutoff.isoformat()
        counts = {}
        for stem, (out_name, cols) in TABLES.items():
            if stem == "loan":
                part = loan[loan["_granted"] <= cutoff].copy()
                part["status"] = [
                    loan_status_at(s, g, int(dur), cutoff, b == last)
                    for s, g, dur in zip(part["status"], part["_granted"], part["duration"])
                ]
            else:
                df = t[stem]
                part = df[df["_batch"] == b].copy()
            if part.empty:
                continue
            part = part[cols].assign(batch_id=b, extracted_at=extracted_at)
            write_csv(part, folder / f"{out_name}.csv")
            counts[out_name] = len(part)
        manifest.append({"batch_id": b, "cutoff": extracted_at, "row_counts": counts})
        print(f"batch_{b:03d}  cutoff {extracted_at}  " + ", ".join(f"{k}={v}" for k, v in counts.items()))

    (args.out / "manifest.json").write_text(json.dumps(manifest, indent=2))
    print(f"\nWrote {len(manifest)} batches to {args.out}")


if __name__ == "__main__":
    main()
