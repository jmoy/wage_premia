"""Seven-category decomposition and the four robustness checks."""
import json

import numpy as np
import pandas as pd

from akm import estimate, panel
from fit import BUILD, OUT, variance


def comparisons():
    cfg = json.loads((BUILD / "design.json").read_text())
    d = pd.read_parquet(BUILD / "sample.parquet")
    broad, _ = panel(d.assign(node=d.broad), "So")
    coarse = estimate(broad, cfg)
    coarse.moments.to_csv(OUT / "broad.csv", index=False)
    residual = {"broad": variance(coarse.residual, d.w)}
    del broad, coarse

    data, nodes = panel(d, cfg["reference"])
    jobs = pd.DataFrame({"node": nodes})
    for name in ["state_wave", "business", "unweighted"]:
        x = data.copy()
        if name == "state_wave":
            # The workers absorb one baseline wave per state.
            later = d.wave != d.wave.min()
            x.loc[later, "sw"] = (pd.factorize(d.loc[later, "sw"], sort=True)[0] + 1).astype(x.sw.dtype)
        elif name == "business":
            x = x.add_column("business", [d.business.to_numpy(float)], dtype="float")
        else:
            x["w"] = 1.
        fit = estimate(x, business=name == "business")
        jobs[name] = fit.gamma_hat_dict["psi"]
        # Score even the unweighted fit with the original survey weights.
        residual[name] = np.average(fit.residual**2, weights=d.w)
        del fit, x
    for name, keep in [("half_a", d.half), ("half_b", ~d.half)]:
        half, _ = panel(d[keep].reset_index(drop=True), cfg["reference"])
        jobs[name] = estimate(half).gamma_hat_dict["psi"]
    jobs.to_csv(OUT / "comparisons.csv", index=False)
    pd.DataFrame([residual]).to_csv(OUT / "residual.csv", index=False)


if __name__ == "__main__":
    comparisons()
