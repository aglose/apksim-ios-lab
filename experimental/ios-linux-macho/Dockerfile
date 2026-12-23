FROM ubuntu:24.04

RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc libc6-dev zlib1g-dev unzip python3 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/apksim-ios-linux
COPY runtime/objc_msgSend_arm64.S runtime/ios_linux_runner.c ./
RUN gcc -O2 -Wall -Wextra -Werror -o /usr/local/bin/apksim-ios-linux \
    objc_msgSend_arm64.S ios_linux_runner.c -lz -lm

COPY fixtures/DemoApp.ipa /app/DemoApp.ipa
COPY fixtures/MultiScreenApp.ipa /app/MultiScreenApp.ipa
COPY verify_linux_ipa.py /opt/apksim-ios-linux/verify_linux_ipa.py

EXPOSE 7600
ENTRYPOINT ["/usr/local/bin/apksim-ios-linux", "--control", "7600", "/app/MultiScreenApp.ipa"]
