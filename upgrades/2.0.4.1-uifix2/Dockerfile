# OpenAlgo 2.0.4.1 (upstream commit f9b012e) + Alpha UI fixes (uifix2):
#   - Order Book / Trade Book time column shows date + time in IST
#   - Positions P&L % includes lot_size (Delta contract size) and is derived
#     from REST P&L when no live LTP is available
# Same patch as 2.0.3.8-uifix1, rebased onto 2.0.4.1 (OrderBook.tsx/TradeBook.tsx
# needed a manual rebase; neither fix is upstream yet).
# Only frontend/dist is replaced; no Python/backend files are changed.
#
# Base = the official multi-arch image built from f9b012e by marketcalls' CI
# (label org.opencontainers.image.revision=f9b012efd673aad7f8f42c93f8107a6bb456cc13,
# tag f9b012e). f9b012e is the last code commit before the v2.0.4.1 release
# commit 3806091, which only adds the auto-built frontend dist.
FROM marketcalls/openalgo@sha256:e398006551519a2761ccf6f5e70c326d09c15a48ae742f1f3587bb09cd48354d
USER root
RUN rm -rf /app/frontend/dist
COPY --chown=appuser:appuser dist /app/frontend/dist
USER appuser
LABEL org.opencontainers.image.version="2.0.4.1-uifix2" \
      org.opencontainers.image.revision="f9b012efd673aad7f8f42c93f8107a6bb456cc13" \
      alpha.base.digest="sha256:e398006551519a2761ccf6f5e70c326d09c15a48ae742f1f3587bb09cd48354d" \
      alpha.patch="uifix.patch (OrderBook/TradeBook date+time, Positions P&L % lot_size)"
