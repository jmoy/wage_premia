from time import perf_counter

import bipartitepandas as bpd
import numpy as np
import pandas as pd
import pytwoway as tw
from scipy.linalg import cho_factor, cho_solve
from scipy.sparse import csr_matrix, hstack
from scipy.sparse.linalg import splu


def panel(d, reference):
    """Encode in person-wave order, with the reference job and first wave numbered zero."""
    nodes = [reference] + sorted(set(d.node) - {reference})
    frame = pd.DataFrame(dict(i=pd.factorize(d.person)[0], j=pd.Categorical(d.node, nodes).codes.astype(int),
                              t=d.wave, y=d.y, w=d.w))
    frame = frame.assign(sw=d.wave - d.wave.min(), agequad=d.agequad, agecube=d.agecube)
    data = bpd.BipartiteDataFrame(
        frame, custom_categorical_dict={"sw": True}, custom_dtype_dict={"sw": "categorical"},
        custom_how_collapse_dict={"sw": "first"})
    return data.gen_m(force=True, copy=False), nodes


def covariance(left, right, w):
    """Symmetric weighted cross-products for the plug-in and the paired trace draws."""
    total = w.sum()
    x = left - (left @ w / total)[:, None]
    y = right - (right @ w / total)[:, None]
    product = (x * w) @ y.T / total
    return (product + product.T) / 2


class Pooled:
    """Cell means for Table 4 and worker projections for Table 6."""
    def __init__(self, d):
        self.cell = pd.factorize(d.strata)[0]
        self.worker = pd.factorize(d.person)[0]
        self.count = np.bincount(self.worker)
        men = d.drop_duplicates("person")
        factors = pd.get_dummies(men[["edu5", "caste", "state"]], drop_first=True, dtype=float, sparse=True)
        birth = men.born.to_numpy()
        cubic = np.polynomial.polynomial.polyvander((birth - birth.mean()) / birth.std(), 3)
        self.X = hstack([csr_matrix(cubic), factors.sparse.to_coo()], format="csr")

    def reweight(self, w):
        self.cell_w = np.bincount(self.cell, weights=w)
        self.mean_w = np.bincount(self.worker, weights=w) / self.count
        self.factor = cho_factor((self.X.T @ self.X.multiply(self.mean_w[:, None])).toarray())

    def means(self, x, w):
        return np.bincount(self.cell, weights=w * x) / self.cell_w

    def fitted(self, alpha):
        return self.X @ cho_solve(self.factor, self.X.T @ (self.mean_w * alpha))


class PaperFE(tw.FEControlEstimator):
    """Factor the weighted normal equations once, eliminating the diagonal worker block first."""
    def _prep_matrices(self):
        super()._prep_matrices()
        a, b = self.nf - 1, self.nf - 1 + self.nw
        self.order = np.r_[np.arange(a, b), np.arange(a), np.arange(b, self.n_cov)]
        self.factor = splu(self.AtDpA[self.order, :][:, self.order].tocsc(),
                           permc_spec="NATURAL", diag_pivot_thresh=0)

    def _mult_AAinv(self, v):
        start = perf_counter()
        result = np.empty_like(v, dtype=float)
        result[self.order] = self.factor.solve(v[self.order])
        self.last_invert_time = perf_counter() - start
        return result

    def _estimate_ols(self):
        # PyTwoWay releases the design at the end of fit().
        super()._estimate_ols()
        self.residual = self.Y - self._mult_A(self.gamma_hat)
        self.w = self.adata.w.to_numpy()
        self.i = self.adata.i.to_numpy()
        self.j = self.adata.j.to_numpy()
        if self.inference is not None:
            self.se = self.job_se(*self.inference)
        if self.correction:
            self.leverage = self.leverages()
            self.sii = self.error_variances()
            self.moments = self.leave_out()

    def job_se(self, town, jobs):
        # CRV1: worker effects are nested in towns. Count the intercept once.
        cluster = pd.factorize(town)[0]
        g = cluster.max() + 1
        k = self.n_cov - self.nw + 1
        adjust = g / (g - 1) * (self.nn - 1) / (self.nn - k)
        se = np.full(self.nf, np.nan)
        se[0] = 0
        for j in jobs:
            unit = np.zeros(self.n_cov)
            unit[j - 1] = 1
            score = self._mult_A(self._mult_AAinv(unit), weighted=True) * self.residual
            sums = np.bincount(cluster, weights=score)
            se[j] = np.sqrt(adjust * (sums @ sums))
        return se

    def leverages(self):
        # Worker projection plus projection on within-worker demeaned regressors.
        w, i = self.w, self.i
        h = w / np.bincount(i, weights=w)[i]
        means = csr_matrix((h, (i, np.arange(self.nn))), shape=(self.nw, self.nn))
        x = self.A[:, self.order[self.nw:]].tocsr()
        z = x - (means @ x)[i]
        gram = (z.T @ z.multiply(w[:, None])).toarray()
        inv = cho_solve(cho_factor(gram), np.eye(len(gram)))
        for start in range(0, self.nn, 8192):
            rows = slice(start, start + 8192)
            block = z[rows]
            h[rows] += w[rows] * block.multiply(block @ inv).sum(axis=1).A1
        return h

    def error_variances(self):
        # Survey weights require observation-level leverage even for single-job workers.
        base = (self.Y - np.average(self.Y, weights=self.w)) * self.residual
        return base / (1 - self.leverage)

    def effects(self, beta):
        def term(k):
            return beta[slice(*self.cov_indices[k])]
        alpha = term("alpha")
        d = self.adata
        age = term("agequad")[0] * d.agequad.to_numpy() + term("agecube")[0] * d.agecube.to_numpy()
        x = np.array([alpha[self.i], np.r_[0., term("sw")][d.sw.to_numpy()],
                      np.r_[0., term("psi")][self.j], age])
        values = {"report": x}
        if self.pool is not None:
            values["between"] = np.array([self.pool.means(v, self.w) for v in x])
            values["worker"] = np.array([alpha, self.pool.fitted(alpha)])
        return values

    def leave_out(self):
        weights = {"report": self.w}
        if self.pool is not None:
            self.pool.reweight(self.w)
            weights.update(between=self.pool.cell_w, worker=self.pool.mean_w)

        def products(left, right):
            return {k: covariance(left[k], right[k], w) for k, w in weights.items()}

        values = self.effects(self.gamma_hat)
        if self.pool is not None:
            self.report = values["report"]
        plugin = products(values, values)
        # Paired signs retain negative leave-out variances in the trace estimate.
        root, sign = np.sqrt(np.abs(self.sii)), np.sign(self.sii)
        rng = np.random.default_rng(self.correction["seed"])
        draws = []
        for _ in range(self.correction["traces"]):
            error = root * (2 * rng.integers(0, 2, self.nn) - 1)
            draws.append(products(self.effects(self._solve(error)), self.effects(self._solve(sign * error))))
        rows = []
        for key, matrix in plugin.items():
            traces = np.stack([draw[key] for draw in draws])
            bias, mcse = traces.mean(axis=0), traces.std(axis=0) / np.sqrt(len(draws))
            labels = ["W", "fitted"] if key == "worker" else ["W", "P", "D", "age"]
            for i, j in zip(*np.triu_indices(len(matrix))):
                if key == "worker" and i != j:
                    continue
                rows.append((key, labels[i], labels[j], matrix[i, j], bias[i, j],
                             matrix[i, j] - bias[i, j], mcse[i, j]))
        return pd.DataFrame(rows, columns=["scope", "left", "right", "plugin", "bias", "corrected", "mcse"])


def estimate(data, correction=None, pool=None, inference=None, business=False):
    controls = ["agequad", "agecube"] + (["business"] if business else [])
    params = tw.fecontrol_params({"categorical_controls": ["sw"],
                                  "continuous_controls": controls,
                                  "feonly": True, "ho": False, "he": False,
                                  "preconditioner": None, "progress_bars": False})
    fit = PaperFE(data, dict(params))
    fit.correction, fit.pool, fit.inference = correction, pool, inference
    fit.fit()
    return fit
