#!/usr/bin/env python3
"""Figure 3. Company emission intensities in five four-digit SIC industries."""

import argparse
from pathlib import Path

import matplotlib.pyplot as plt
import pandas as pd
import seaborn as sns


FIGURES = Path(__file__).resolve().parents[1] / "output" / "figures"
SECTORS = {
    2821: "Plastic\nMaterials",
    2834: "Pharmaceutical\nPreparations",
    3711: "Motor Vehicle\nBodies",
    3714: "Motor Vehicle\nParts",
    2844: "Perfumes and\nCosmetics",
}


def company_intensities(path):
    """Pool segments within each company and SIC before dividing by sales."""
    keys = ["SIC_CODE", "FACTSET_ENTITY_ID"]
    amounts = ["g_S1", "g_S2", "g_S3", "SALES"]
    data = pd.read_csv(path, usecols=keys + amounts)
    data = data.loc[data["SIC_CODE"].isin(SECTORS)]
    missing = set(SECTORS).difference(data["SIC_CODE"])
    if missing:
        raise ValueError(f"Missing SIC codes: {sorted(missing)}")
    if data.isna().any().any() or (data["SALES"] <= 0).any():
        raise ValueError("Figure 3 requires complete segment records and positive sales.")

    totals = data.groupby(keys, as_index=False)[amounts].sum()
    # Step 5 reports emissions in tonnes and sales in millions of USD.
    emissions = totals["g_S1"] + totals["g_S2"] + totals["g_S3"]
    totals["intensity"] = emissions / (100 * totals["SALES"])
    totals["industry"] = totals["SIC_CODE"].map(SECTORS)
    return totals[["industry", "intensity"]]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=FIGURES / "df_p_SIC_S123.csv")
    parser.add_argument("--output", type=Path, default=FIGURES / "box_pickup.pdf")
    args = parser.parse_args()

    data = company_intensities(args.input)
    plt.rcParams["font.sans-serif"] = ["Arial", "Liberation Sans", "DejaVu Sans"]
    fig, ax = plt.subplots(figsize=(7, 6))
    groups = dict(data=data, x="industry", y="intensity", order=list(SECTORS.values()), ax=ax)
    sns.boxplot(**groups, color="#D7E1EE", showfliers=False, medianprops={"color": "none"})
    ax.set_ylim(0, 30)
    sns.swarmplot(**groups, color="#082567", size=3.4, alpha=0.8)
    ax.set_xlabel("SIC Code Label", fontsize=12)
    ax.set_ylabel(r"Scope 1+2+3 Emission Intensity (ton CO$_{2}$eq/10k USD)", fontsize=12)
    ax.tick_params(axis="x", labelsize=9)
    ax.tick_params(axis="y", length=5, direction="in")
    ax.grid(False)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(args.output, bbox_inches="tight")
    plt.close(fig)


if __name__ == "__main__":
    main()
