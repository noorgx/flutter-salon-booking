# Flutter 3.50.3 (official release archive, checksum pinned) on the cirruslabs image for its Android SDK and JDK 21.
FROM ghcr.io/cirruslabs/flutter:stable
ARG FLUTTER_URL=https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.3-stable.tar.xz
ARG FLUTTER_SHA256=2e33e549e2dc61593bad95296ca55da2bae072c2d84e9c010d80a982037364ce
RUN rm -rf /sdks/flutter && curl -fsSL "$FLUTTER_URL" -o /tmp/flutter.tar.xz \
    && echo "$FLUTTER_SHA256  /tmp/flutter.tar.xz" | sha256sum -c - \
    && tar -xJf /tmp/flutter.tar.xz -C /sdks && rm /tmp/flutter.tar.xz \
    && git config --global --add safe.directory /sdks/flutter \
    && flutter config --no-analytics && flutter precache --android --no-ios --no-web --no-linux \
    && flutter --version
WORKDIR /work
