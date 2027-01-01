ARG BUILD_FROM=ghcr.io/ruvnet/wifi-densepose:latest
FROM ${BUILD_FROM}
COPY run.sh /run.sh
COPY udpfilter-aarch64 /usr/local/bin/udpfilter
RUN chmod +x /run.sh /usr/local/bin/udpfilter
ENTRYPOINT ["/run.sh"]
CMD []
