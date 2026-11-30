# OpenAlgo 2.0.3.8 (upstream commit 948c774) + Alpha UI fixes (uifix1):
#   - Order Book / Trade Book time column shows date + time in IST
#   - Positions P&L % includes lot_size (Delta contract size) and is derived
#     from REST P&L when no live LTP is available
# Only frontend/dist is replaced; no Python/backend files are changed.
FROM marketcalls/openalgo@sha256:611df1811223dd365ccb0921fac8ea66794e34684a0d01d2a5eab4d5ae86b052
USER root
RUN rm -rf /app/frontend/dist
COPY --chown=appuser:appuser dist /app/frontend/dist
USER appuser
LABEL org.opencontainers.image.version="2.0.3.8-uifix1" \
      org.opencontainers.image.revision="948c774a2aadab3f93d0a2ab2d87621f28de8408" \
      alpha.base.digest="sha256:611df1811223dd365ccb0921fac8ea66794e34684a0d01d2a5eab4d5ae86b052" \
      alpha.patch="uifix.patch (OrderBook/TradeBook date+time, Positions P&L % lot_size)"
