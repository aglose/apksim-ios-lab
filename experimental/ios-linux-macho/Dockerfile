# The Linux iOS runner. Build from the repository's root:
#   docker buildx build --platform linux/arm64 --load -t apksim-ios-linux -f experimental/ios-linux-macho/Dockerfile .
# The Mach-O half (frameworks and test apps) is cross-compiled on the build machine's own CPU; only the small ELF host is
# compiled for arm64, so an x86_64 machine emulates little.
FROM --platform=$BUILDPLATFORM ubuntu:24.04 AS macho
RUN apt-get update && apt-get install -y --no-install-recommends clang-18 lld-18 llvm-18 python3 && rm -rf /var/lib/apt/lists/*
WORKDIR /src/experimental/ios-linux-macho
COPY experimental/ios-linux-macho/ ./
RUN python3 build.py frameworks apps

FROM ubuntu:24.04 AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends \
    libcairo2 libfreetype6 libcurl4t64 libjpeg-turbo8 libpcre2-16-0 ca-certificates fonts-inter fonts-dejavu-core python3 tzdata \
    && rm -rf /var/lib/apt/lists/*

FROM runtime AS dev
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc libc6-dev zlib1g-dev libcairo2-dev libfreetype-dev libcurl4-openssl-dev libjpeg-dev libpcre2-dev \
    && rm -rf /var/lib/apt/lists/*

FROM dev AS host
WORKDIR /src
COPY native/ios/common/ native/ios/common/
COPY experimental/ios-linux-macho/ experimental/ios-linux-macho/
RUN python3 experimental/ios-linux-macho/build.py host

FROM runtime
COPY --from=host /src/experimental/ios-linux-macho/build/apksim-ios-linux /opt/apksim-ios-linux/
COPY --from=macho /src/experimental/ios-linux-macho/build/ApksimKit.dylib /opt/apksim-ios-linux/
COPY --from=macho /src/experimental/ios-linux-macho/build/apps/ /opt/apksim-ios-linux/apps/
COPY experimental/ios-linux-macho/fixtures/ /opt/apksim-ios-linux/fixtures/
COPY experimental/ios-linux-macho/tests/ /opt/apksim-ios-linux/tests/
RUN ln -s /opt/apksim-ios-linux/apksim-ios-linux /usr/local/bin/apksim-ios-linux
EXPOSE 7600
ENTRYPOINT ["/usr/local/bin/apksim-ios-linux"]
