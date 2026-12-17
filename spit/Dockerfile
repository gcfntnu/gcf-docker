# SPIT, a candidate method for differential transcript usage (DTU), for the method benchmark in gcf-benchmarks.
# Experimental: gcf-workflows does not use this image. SPIT (https://github.com/berilerdogdu/SPIT, GPL-3) calls genes
# by a p-value cut-off that it finds from random splits of the control samples. The image also has h5py, anndata and mudata,
# for the benchmark's fit script to read its bulk MuData objects.
#
# SPIT comes from its PyPI sdist, checked by sha256 and installed without dependencies; everything it and the reader need is
# pinned in requirements.txt. The build fails unless the installed versions are those pins. packages.txt records the build:
#   docker run --rm gcfntnu/spit:<tag> pip list --format=freeze > packages.txt
# smoke/run.sh <tag> runs SPIT end to end on made-up counts with planted switches, as Apptainer runs it.
FROM gcfntnu/python-base-conda:3.12@sha256:c85b3eeab4142a276049b1df3ab10eb2dfd5fa9f640d4c8c78dfd913f99359bf

ENV SPIT_VER=2.1.2
ENV SPIT_BUILD=2.1.2
# SPIT imports matplotlib on every call; on a read-only root it cannot make /.config/matplotlib and warns each run.
ENV MPLCONFIGDIR=/tmp/matplotlib
ARG SPIT_SHA256=cb0f37d501c81825e1d97ea22a4c7d1f1dd7c176a8494fc97d982a7043bb8492

COPY requirements.txt check_versions.py /opt/spit/
RUN pip install --no-cache-dir --root-user-action=ignore -r /opt/spit/requirements.txt && \
    pip download --no-cache-dir --no-deps --no-binary :all: spit==${SPIT_VER} -d /tmp/spit && \
    echo "${SPIT_SHA256}  /tmp/spit/spit-${SPIT_VER}.tar.gz" | sha256sum -c - && \
    pip install --no-cache-dir --no-deps --root-user-action=ignore /tmp/spit/spit-${SPIT_VER}.tar.gz && \
    rm -rf /tmp/spit /root/.cache

RUN pip check && python /opt/spit/check_versions.py /opt/spit/requirements.txt && spit -h > /dev/null
