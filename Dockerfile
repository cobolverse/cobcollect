# SPDX-License-Identifier: MIT
FROM ubuntu:26.04
RUN apt-get update && apt-get install -y --no-install-recommends \
    gnucobol3 make gcc libc6-dev libmicrohttpd-dev libcurl4-openssl-dev libssl-dev ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /opt
COPY Makefile .
COPY src src/
RUN make build && cp build/cobcollect /opt/cobcollect
USER 10001:10001
ENTRYPOINT ["/opt/cobcollect"]
