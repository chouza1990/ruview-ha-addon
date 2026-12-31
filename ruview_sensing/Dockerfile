ARG BUILD_FROM=ghcr.io/ruvnet/wifi-densepose:latest
FROM ${BUILD_FROM}
COPY run.sh /run.sh
RUN chmod +x /run.sh
ENTRYPOINT ["/run.sh"]
CMD []
