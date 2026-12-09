FROM gcfntnu/build-base:22.04

ENV CELLRANGER_VER=11.0.0
ENV PATH=/opt/cellranger-$CELLRANGER_VER:$PATH
ENV DEBIAN_FRONTEND=noninteractive

# ADD unpacks either official Linux archive directly into the image.
ARG CELLRANGER_ARCHIVE=cellranger-${CELLRANGER_VER}.tar.gz
ADD files/${CELLRANGER_ARCHIVE} /opt/

RUN apt-get update  &&  apt-get install -y ca-certificates && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*


RUN \
  mkdir -p /opt/gffread && \
  cd /opt/gffread && \
  git clone https://github.com/gpertea/gclib && \
  git clone https://github.com/gpertea/gffread && \
  cd gffread && \
  make release

ENV PATH=/opt/gffread/gffread:$PATH

RUN cellranger --version | grep -E '(^|[^0-9])11\.0\.0$' && \
    cellranger count --help >/dev/null && cellranger aggr --help >/dev/null && \
    cellranger buildref gex --help >/dev/null && cellranger buildref gtf --help >/dev/null && \
    gffread --version
