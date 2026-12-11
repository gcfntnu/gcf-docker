# Salmon 2 (COMBINE-lab/salmon 2.x, the Rust rewrite), for gcf-workflows' `salmon2` key: rnaseq's alternative
# quantifier `quant.method: salmon2`, with its own index (2.x cannot read a 1.x index). The `salmon` directory stays
# the 1.x image. The release binary needs glibc 2.28 or newer; the checksum is the release's sha256.sum entry.
FROM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391

ARG SALMON_VER=2.13.0
ARG SALMON_SHA256=40e45f61d020abff40f348c01419345b690230b935eb0a7c66c58fe20d634ece
ADD --checksum=sha256:${SALMON_SHA256} \
    https://github.com/COMBINE-lab/salmon/releases/download/v${SALMON_VER}/salmon-cli-x86_64-unknown-linux-gnu.tar.xz /tmp/salmon.tar.xz

RUN apt-get update && apt-get install -y --no-install-recommends xz-utils && \
    tar -xJf /tmp/salmon.tar.xz -C /tmp && \
    install -m 0755 /tmp/salmon-cli-x86_64-unknown-linux-gnu/salmon /usr/local/bin/salmon && \
    install -D -m 0644 /tmp/salmon-cli-x86_64-unknown-linux-gnu/LICENSE /usr/local/share/doc/salmon/LICENSE && \
    apt-get purge -y xz-utils && apt-get autoremove -y && rm -rf /var/lib/apt/lists/* /tmp/* && \
    salmon --version | grep -qx "salmon ${SALMON_VER}"
