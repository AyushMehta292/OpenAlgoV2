# openalgo-alpha:2.0.3.8-uifix1

OpenAlgo 2.0.3.8 (marketcalls/openalgo commit 948c774, image
`marketcalls/openalgo@sha256:611df1811223dd365ccb0921fac8ea66794e34684a0d01d2a5eab4d5ae86b052`)
with a rebuilt frontend carrying `uifix.patch`:

- Order Book and Trade Book: the time column shows date + time in IST, e.g.
  `30-Nov-2026 05:30:02 am` (Fyers `orderDateTime`, Delta ISO/epoch `created_at`,
  and the other broker shapes; unreadable values are shown raw, never "Invalid Date").
- Positions: P&L % uses `average_price x quantity x lot_size` as the investment (Delta
  contract sizes 0.001 BTC / 0.01 ETH), is derived from the REST P&L when no live LTP has
  arrived, and string quantities are coerced. Closed positions (qty 0) still show 0%.

## Rebuild

```bash
git clone https://github.com/marketcalls/openalgo && cd openalgo
git checkout 948c774a2aadab3f93d0a2ab2d87621f28de8408
git apply /path/to/uifix.patch
cd frontend && npm ci && npm run build && cd ..
mkdir ctx && cp -a frontend/dist ctx/dist && cp /path/to/Dockerfile ctx/
docker build -t openalgo-alpha:2.0.3.8-uifix1 ctx
```
