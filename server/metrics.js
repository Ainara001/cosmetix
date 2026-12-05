'use strict';

/**
 * Response-time statistics per route, kept in memory: the last `size` samples
 * of each key in a ring buffer, percentiles computed on request. Restarting the
 * process starts a new measurement period (`since`).
 */
function createMetrics({ size = 2000, now = () => Date.now() } = {}) {
  const since = now();
  const series = new Map();

  function record(key, ms) {
    let s = series.get(key);
    if (!s && series.size >= 100) {
      // ponytail: a fixed cap on route names, so odd paths cannot grow the map
      key = '(other)';
      s = series.get(key);
    }
    if (!s) {
      s = { buf: new Float64Array(size), n: 0, count: 0 };
      series.set(key, s);
    }
    s.buf[s.n % size] = ms;
    s.n += 1;
    s.count += 1;
  }

  function quantile(sorted, q) {
    // nearest-rank percentile
    return sorted[Math.min(sorted.length - 1, Math.max(0, Math.ceil(q * sorted.length) - 1))];
  }

  function snapshot() {
    const routes = {};
    for (const [key, s] of series) {
      const k = Math.min(s.n, size);
      const v = Array.from(s.buf.subarray(0, k)).sort((a, b) => a - b);
      const r1 = (x) => Math.round(x * 10) / 10;
      routes[key] = {
        count: s.count,
        window: k,
        p50: r1(quantile(v, 0.5)),
        p95: r1(quantile(v, 0.95)),
        p99: r1(quantile(v, 0.99)),
        max: r1(v[k - 1]),
        mean: r1(v.reduce((a, b) => a + b, 0) / k),
      };
    }
    return { since: new Date(since).toISOString(), uptimeS: Math.round((now() - since) / 1000), routes };
  }

  return { record, snapshot };
}

/** A short, bounded route name: ids become ":id", unknown paths one bucket. */
function routeKey(method, pathname, known) {
  if (!known) return `${method} (other)`;
  const p = pathname.replace(/\/\d+(?=\/|$)/g, '/:id');
  return `${method} ${p}`;
}

module.exports = { createMetrics, routeKey };
