"""Pooled and schooling fits under the same sequence of town multipliers."""
import json
from pathlib import Path

import numpy as np
import pandas as pd

from akm import Pooled, estimate, panel

BUILD = Path("build")
OUT = BUILD / "estimates"


def variance(x, w):
    return np.average((x - np.average(x, weights=w))**2, weights=w)


def fit_sample(name, cfg, multipliers):
    d = pd.read_parquet(BUILD / f"{name}.parquet")
    data, nodes = panel(d, cfg["reference"])
    towns = multipliers.index.get_indexer(d.town)
    pool = Pooled(d) if name == "sample" else None
    reported = [j for j, node in enumerate(nodes) if j and node in cfg["major"]]
    moments, totals = [], []
    for draw, weights in enumerate(multipliers.to_numpy().T):
        if draw % 10 == 0:
            print(f"{name}, draw {draw}/{multipliers.shape[1] - 1}", flush=True)
        data["w"] = d.w * weights[towns]
        inference = (d.town, reported) if draw == 0 else None
        fit = estimate(data, cfg, pool, inference)
        moments.append(fit.moments.assign(draw=draw))
        totals.append(dict(draw=draw, variance=variance(data.y, fit.w), residual=variance(fit.residual, fit.w)))
        if draw == 0:
            jobs = pd.DataFrame(dict(node=nodes, premium=fit.gamma_hat_dict["psi"], se=fit.se))
            if pool is not None:
                pd.DataFrame(dict(parameters=[fit.n_cov], max_leverage=[fit.leverage.max()])).to_csv(
                    OUT / "fit.csv", index=False)
            else:
                jobs = jobs[jobs.node.isin(cfg["major"])]
            jobs.to_csv(OUT / f"{name}.csv", index=False)
        if pool is not None:
            pd.DataFrame(fit.report.T, columns=["W", "P", "D", "age"]).to_parquet(OUT / f"effects{draw}.parquet")
        del fit
    pd.DataFrame(totals).to_csv(OUT / f"{name}_totals.csv", index=False)
    pd.concat(moments).to_csv(OUT / f"{name}_moments.csv", index=False)


if __name__ == "__main__":
    config = json.loads((BUILD / "design.json").read_text())
    mult = pd.read_parquet(BUILD / "multipliers.parquet").set_index("town")
    for model in ["sample", *config["tiers"]]:
        fit_sample(model, config, mult)
