"""Check public results against the manuscript. Private inputs stay local."""
import argparse
import json
import re
from hashlib import sha256
from pathlib import Path

import numpy as np
import pandas as pd


ROOT = Path(__file__).resolve().parents[1]
# Published precision. These values are test expectations, never generation inputs.
TABLE2 = {
    "Agriculture": (17.9, 9.2, 72.9, 14),
    "Mining": (48.3, 6.6, 45.1, 216),
    "Construction": (4.7, 1.8, 93.5, 113),
    "Manufacturing": (22.9, 5.5, 71.6, 2493),
    "Transportation": (55.0, 3.6, 41.3, 572),
    "Wholesale": (16.6, 5.3, 78.1, 180),
    "Retail": (4.7, 13.5, 81.9, 348),
    "Finance": (2.8, 3.7, 93.4, 585),
    "Services": (7.5, 8.7, 83.8, 528),
    "Public": (25.1, 3.1, 71.8, 46),
    "Total": (31.0, 5.5, 63.6, 5095),
}
COUNTRIES = {"United States": "USA", "Japan": "JPN", "France": "FRA", "United Kingdom": "GBR",
             "Germany": "DEU", "Canada": "CAN", "Brazil": "BRA", "Spain": "ESP", "India": "IND"}


def check(ok, label):
    if not ok:
        raise ValueError(label)


def close(a, b, label):
    np.testing.assert_allclose(a, b, rtol=1e-12, atol=0, equal_nan=False, err_msg=label)


def table_rows(tex, label, keys, columns):
    block, found, _ = tex.partition(r"\label{" + label + "}")
    check(found, f"Missing table {label}")
    rows = {}
    for line in block.rsplit(r"\begin{table", 1)[-1].splitlines():
        cells = line.split("&")
        if len(cells) != columns + 1 or not re.match(r"^\s*[\d,.]+\s*$", cells[1]):
            continue
        # Some labels wrap inside a nested tabular.
        label_text = re.sub(r"^.*?@\{\}\}", "", cells[0].strip())
        key, = [k for k in keys if label_text.startswith(k)]
        check(key not in rows, f"Duplicate {key} row")
        rows[key] = tuple(float(x.split("\\")[0].strip().replace(",", "")) for x in cells[1:])
    check(set(rows) == set(keys), f"Missing rows in {label}")
    return rows


def check_notebook(root, name, numbers):
    # Detect old rendered results even if the notebook source itself is unchanged.
    digest = sha256()
    for number in numbers:
        path, = root.glob(f"{number:02d}_*.csv")
        digest.update(path.read_bytes().replace(b"\\r\\n", b"\\n"))
    nb = json.loads((ROOT / "notebooks" / name).read_text(encoding="utf-8"))
    outputs = [out for c in nb["cells"] for out in c.get("outputs", [])]
    check(not any(out["output_type"] == "error" for out in outputs), f"Error in {name}")
    recorded = "".join("".join(out.get("text", [])) for out in outputs)
    check("Checkpoint SHA-256 " + digest.hexdigest() in recorded, f"Rerun {name} with the current CSVs")


def check_private_totals(output, sic, amounts, cov, diag):
    # Recompute directly from the two distinct source tables. Only aggregates are compared.
    segments = pd.read_csv(output / "figures/df_p_SIC_S123.csv", float_precision="round_trip")
    raw = segments.groupby("SIC_1_desc")
    by_sic = raw[["g_S1", "g_S2", "g_S3"]].sum()
    close(by_sic.sum(), amounts.sum(), "04 vs figure totals")
    published = sic.set_index("sic_division").sort_index()
    check(published.index.equals(by_sic.index), "08 industry labels")
    close(raw.size(), published.n_sectors, "08 counts")
    close(by_sic.div(by_sic.sum(axis=1), axis=0), published[["share_S1", "share_S2", "share_S3"]], "08 shares")
    q = pd.read_csv(output / "2015/q_est_20240406.csv", float_precision="round_trip")
    close(q[["g_S1", "g_S2_EMRIO", "g_S23_EMRIO", "g_S3_T"]].sum(),
          diag[["scope1_total", "scope2_total", "scope23_total", "scope3_total"]], "03 vs full totals")
    key = "FACTSET_ENTITY_ID"
    matched = q[~q[key].str.startswith("Others-")].drop_duplicates(key + "_SEGMENT_SUB")
    firms = matched.groupby(key)[["g_S1", "g_S23_EMRIO", "g_S3_T"]].sum()
    totals = firms.g_S1 + firms.g_S23_EMRIO
    check(len(firms) == diag.matched_companies and (firms.g_S3_T > totals / 2).sum()
          == diag.scope3_majority_companies, "03 dominance")
    ids = pd.read_csv(output / "figures/df_fig1_20240406.csv", usecols=[key])[key]
    check(ids.is_unique and ids.isin(totals.index).all(), "Incomplete coverage join")
    close([totals.sum(), totals.loc[ids].sum()],
          cov.loc[["matched_companies", "reported_denominator_comparison"], "numerator_value"], "10 totals")
    print("Private totals, industry rows, dominance and coverage match before rounding.")


def check_manuscript(args, industry, estimates, interval):
    tex = re.sub(r"(?<!\\)%[^\n]*", "", args.manuscript.read_text(encoding="utf-8"))
    check(table_rows(tex, "ratio", TABLE2, 4) == industry, "Table 2 differs from checkpoints 04/08")
    print("Table 2 matches all 44 numeric cells.")
    text = " ".join(tex.replace(r"\%", "%").replace("{,}", ",").replace("~", " ").split())
    for phrase, count in [
        ("1.51 times", 3), ("gap of 0.74 Gt", 2), ("85% of the benchmarked companies", 1),
        ("Scope 3 contributes 63.6%", 1), ("1,595 of the 2,026 matched companies (78.7%)", 1),
        ("48.3% and 55.0%", 1), ("83.8% and 93.4%", 1),
        ("2,026 matched companies account for 9.7%", 1), ("comparison accounts for 4.5%", 1),
    ]:
        check(text.count(phrase) == count, f"Review manuscript wording or value near '{phrase}'")
    check(text.count(f"holdout uncertainty interval: {interval}") == 2, "Manuscript 95% interval")
    print("Headline ratio, gap, exceedance, industry shares, dominance and emissions coverage match.")

    # Reconstruct country rows privately because public small cells are masked.
    fig = pd.read_csv(args.output / "figures/df_fig1_20240406.csv", float_precision="round_trip")
    benchmark, reported = fig.g_S3_est, fig.g_S3_CDP_c
    for name, series in [("benchmark", benchmark), ("reported", reported)]:
        close(series.sum(), estimates[f"aggregate_{name}_scope3"], f"{name} total")
    check(len(fig) == estimates["n_reporting_companies"], "Figure 1 size")
    diff = benchmark - reported
    close((diff > 0).mean(), estimates["share_benchmark_exceeds_report"], "Exceedance")
    groups = fig.ISO_COUNTRY.map({v: k for k, v in COUNTRIES.items()}).fillna("Others")
    country = {name: (len(x), round((x > 0).mean(), 2)) for name, x in diff.groupby(groups)}
    country["Total"] = (len(fig), round((diff > 0).mean(), 2))
    check(table_rows(tex, "table_country", country, 2) == country, "Table 1 differs from Figure 1")
    print("Table 1 matches all 22 numeric cells.")
    gap = diff.clip(lower=0)
    share = f"{gap[benchmark / reported > 10].sum() / gap.sum():.1%}"
    printed, = re.findall(r"ratios above 10 account for ([\d.]+%) of the positive", text)
    return [] if printed == share else [f"Positive gap share: manuscript {printed}, calculated {share}"]


def reported_holdouts(root):
    """Check whether both summaries match the reported 30-draw experiment."""
    same = []
    for number, expected in [
        (9, "f8f0dc751ccac16693903888ecebfbbc2c25856d3dee3ae1020fbf49d40b02ff"),
        (15, "cd7388857aa135868eac11f1589d199a3a8178e4a4d903e5da6fbbd63aa6b876"),
    ]:
        path, = root.glob(f"{number:02d}_*.csv")
        same.append(sha256(path.read_bytes().replace(b"\r\n", b"\n")).hexdigest() == expected)
    check(same[0] == same[1], "Use both holdout summaries from the same experiment")
    return same[0]


def check_uncertainty(ui, mc, diag, estimates, root, require_same_run=False):
    archived = reported_holdouts(root)
    if archived:
        print("Verified the summaries of the reported 30-draw experiment.")
    ui = ui.set_index("metric", verify_integrity=True)
    check(len(ui) == 4 and (ui.year == 2015).all(), "09 rows")
    r = ui.loc["ratio_of_aggregate_totals"]
    if require_same_run or not archived:
        metrics = ["g_S2_EMRIO", "g_S23_EMRIO", "g_S3_T", "ratio_of_aggregate_totals"]
        current = [diag.scope2_total, diag.scope23_total, diag.scope3_total, estimates["ratio_of_aggregate_totals"]]
        close(ui.loc[metrics, "point_estimate_original"], current, "Holdout baseline differs from the current estimates")
        check(not archived, "Same-run validation requires matching simulation outputs")
    limits = ["ui95_low", "ui90_low", "ui95_mid", "ui90_high", "ui95_high"]
    check((ui.n_iter == 30).all() and (ui.interval_type == "simulation_based_95pct_uncertainty_interval").all(),
          "09 incomplete draws")
    check(np.isfinite(ui[limits]).all().all() and (np.diff(ui[limits], axis=1) >= 0).all(), "09 quantiles")
    check(r.ui95_low < r.point_estimate_original < r.ui95_high, "09 interval")
    close((ui.ui95_high - ui.ui95_low) / ui.point_estimate_original, ui.relative_width_95, "09 width")
    dist = mc.set_index("metric", verify_integrity=True).value
    if archived:
        widths = [f"{ui.loc[k, 'relative_width_95'] * 50:.3f}" for k in ("g_S2_EMRIO", "g_S23_EMRIO", "g_S3_T")]
        check(widths == ["0.001", "0.061", "0.070"], "Reported global half-widths")
        check(f"{r.relative_width_95 * 50:.1f}" == "4.0", "Reported aggregate ratio half-width")
        check(f"{dist.median_relative_95pct_halfwidth_pct:.2f}" == "0.26", "Median relative half-width")
        counts = [dist.companies_halfwidth_le_0p5pct, dist.companies_halfwidth_le_1pct,
                  dist.companies_halfwidth_le_5pct, dist.companies_halfwidth_gt_5pct,
                  dist.companies_halfwidth_gt_10pct]
        check(counts == [341, 419, 493, 14, 5], "Reported half-width counts")
        check([f"{x / dist.n_companies:.1%}" for x in counts] == ["67.3%", "82.6%", "97.2%", "2.8%", "1.0%"],
              "Reported half-width shares")
    else:
        close(dist.mean_firm_level_ratio, estimates["mean_firm_level_ratio"], "07 vs 15 baseline")
    n = estimates["n_reporting_companies"]
    check(dist.n_holdout_iterations == 30 and dist.n_companies == n, "15 sample")
    check(0 <= dist.companies_halfwidth_le_0p5pct <= dist.companies_halfwidth_le_1pct
          <= dist.companies_halfwidth_le_5pct <= n and dist.companies_halfwidth_gt_5pct
          == n - dist.companies_halfwidth_le_5pct and 0 <= dist.companies_halfwidth_gt_10pct
          <= dist.companies_halfwidth_gt_5pct, "15 interval counts")
    return f"{r.ui95_low:.2f}--{r.ui95_high:.2f}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkpoints", type=Path, default=ROOT / "public_data/checkpoints")
    parser.add_argument("--require-same-run", action="store_true",
                        help="Require holdout baselines to match current point estimates")
    parser.add_argument("--manuscript", type=Path, help="Private main TeX file for direct comparison")
    parser.add_argument("--output", type=Path, help="Private matching pipeline output directory")
    args = parser.parse_args()
    if bool(args.manuscript) != bool(args.output):
        parser.error("Use --manuscript and --output together")

    def read(number):
        path, = args.checkpoints.glob(f"{number:02d}_*.csv")
        return pd.read_csv(path, float_precision="round_trip")

    diag = read(3).set_index("diagnostic", verify_integrity=True).value
    trace = read(13).set_index("stage", verify_integrity=True).total
    eq = read(14).set_index("check", verify_integrity=True).value
    for scope in ["scope1_total", "scope2_total", "scope23_total", "scope3_total"]:
        close(diag[scope], eq[scope], "03 vs 14 " + scope)
    close(trace[["propagate_scope23", "extract_scope2", "compute_scope3_residual"]],
          diag[["scope23_total", "scope2_total", "scope3_total"]], "13 vs 03")
    close(diag.scope23_total, diag.scope2_total + diag.scope3_total, "Scope decomposition")
    cells = ["country", "sic_division"]
    s1, s = [read(k).set_index(cells, verify_integrity=True).sort_index() for k in (2, 4)]
    check(s1.index.equals(s.index) and s1.n_segments.equals(s.n_segments), "02 vs 04 cells")
    close(s1.scope1_total, s.scope1_total, "02 vs 04 Scope 1")
    amounts = s[["scope1_total", "scope2_total", "scope3_total"]]
    close(amounts.sum(axis=1), s.scope123_total, "04 total")
    close(amounts.div(s.scope123_total, axis=0), s[["share_scope1", "share_scope2", "share_scope3"]], "04 shares")
    sic = read(8).query("database == 'EMRIO'")
    shares = sic[["share_S1", "share_S2", "share_S3"]]
    close(shares.sum(axis=1), 1, "08 shares")
    check(len(sic) == 10 and sic.n_sectors.sum() == s.n_segments.sum() == diag.figure_segment_rows, "Segments")
    industry = {x.sic_division.split(",")[0].split()[0]: (round(100*x.share_S1, 1), round(100*x.share_S2, 1),
                round(100*x.share_S3, 1), x.n_sectors) for x in sic.itertuples()}
    industry["Total"] = (*((amounts.sum() / amounts.sum().sum()) * 100).round(1), s.n_segments.sum())
    for name, row in TABLE2.items():
        check(industry[name] == row, f"Table 2 {name} changed: {industry[name]}")
    est = read(7).set_index("metric", verify_integrity=True).value
    country = read(5)
    check(country.n_reporting_companies.sum() == est.n_reporting_companies == 507, "05 vs 07 size")
    b, a = est.aggregate_benchmark_scope3, est.aggregate_reported_scope3
    close([country.benchmark_scope3_total.sum(), country.reported_scope3_total.sum()], [b, a], "05 vs 07 sums")
    close(b / a, est.ratio_of_aggregate_totals, "07 ratio")
    check(f"{b/a:.2f} {(b-a)/1e9:.2f} {est.share_benchmark_exceeds_report:.0%}" == "1.51 0.74 85%", "Headline")
    check(diag.scope3_majority_companies == 1595 and diag.matched_companies == 2026
          and f"{diag.scope3_majority_companies / diag.matched_companies:.1%}" == "78.7%", "Dominance")
    cov = read(10).set_index("sample", verify_integrity=True)
    check(len(cov) == 2 and (cov.numerator_metric == "scope1_plus_scope2plus3").all()
          and (cov.denominator_metric == "full_emrio_scope1_plus_scope2plus3").all(), "10 definitions")
    close(cov.denominator_value, diag.scope1_total + diag.scope23_total, "10 denominator")
    close(cov.numerator_value / cov.denominator_value, cov.coverage_share, "10 shares")
    for name, n, share in [("matched_companies", 2026, "9.7%"), ("reported_denominator_comparison", 507, "4.5%")]:
        check(cov.loc[name, "n_rows"] == n and f"{cov.loc[name, 'coverage_share']:.1%}" == share, "Coverage " + name)
    interval = check_uncertainty(read(9), read(15), diag, est, args.checkpoints, args.require_same_run)
    check_notebook(args.checkpoints, "verify_actual_emrio_checkpoints.ipynb", [*range(1, 11), 15])
    check_notebook(args.checkpoints, "trace_step4_leontief_scope23.ipynb", range(11, 15))
    print("Public point estimates, Table 2 and notebook CSV digests passed.")
    issues = []
    if interval != "1.46--1.58":
        issues.append(f"Review manuscript interval against {interval}")
    if args.manuscript:
        check_private_totals(args.output, sic, amounts, cov, diag)
        issues.extend(check_manuscript(args, industry, est, interval))
    if issues:
        raise SystemExit("BLOCKED\n" + "\n".join(issues))


if __name__ == "__main__":
    main()
