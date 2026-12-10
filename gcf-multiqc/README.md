# GCF MultiQC candidate image

Candidate image **`gcfntnu/gcf-multiqc:1.35-gcf0.1.0-rc4-1`** (Linux amd64).

This build pins plugin commit `11d5bcc15510656bac769d7c31e2772bc559ed55`. The small-RNA report identifies its quantifier, records the running MultiQC version and gives each Cutadapt filter category a fixed color. The FastQC selector uses the project’s declared single-end geometry to match sample IDs across report sections.

The previous issue-13 recipe pinned gcf-multiqc at `95a9a3b74859fc2ce45ecc83960aa9247c257b4d`, the merge of
[gcf-multiqc PR 14](https://github.com/gcfntnu/gcf-multiqc/pull/14)
([issue 13](https://github.com/gcfntnu/gcf-multiqc/issues/13)). It adds
`gcf_smallrna`, a module selected explicitly (`-m gcf_smallrna`) that gives the
gcf-workflows small-RNA report the same sections for both quantification routes,
UNITAS and biocore 2.0. It reads only the per-sample report logs
(`<sample>.smallrna.json`, log version 1) that the workflow's export writes from
the route's MuData object: RNA classes, miRNA statistics and spike-ins in General
Statistics, read lengths by class when the logs carry them, and invalid logs stop
the run. `gcf_smallrna_cutadapt` also names the kit reagent oligos
(gcf-workflows#380). Everything else is as in the issue-11 candidate. The Python
base and dependency lock remain unchanged. See
[candidate validation](VALIDATION-ISSUE13.md) for the tested artifact.

The issue-11 candidate, `1.35-gcf0.1.0-rc4-issue11`
(`sha256:298e4559cfbf7ebc0d2cb0b524234e06777981db1cc7f3758b7cc33c93009357`, plugin
`fca419bbb1d5812f04129710741b2bb7a9209f6f`), preceded the issue-13 candidate. Its record is
[VALIDATION-ISSUE11.md](VALIDATION-ISSUE11.md). It shows UNITAS misc_RNA (Y RNA) and lncRNA as categories and names
the third pass of the small-RNA cutadapt route.

The issue-9 candidate, `1.35-gcf0.1.0-rc4-issue9`
(`sha256:58df7c7fadc670cdb41deab8b9e208f59282eabaa87177936ce4981d1a885f8a`, plugin
`665c4a3c02c14f619cc73852c3d8c1cdfbd53c17`), was selected before the issue-11 candidate; its record is
[VALIDATION-ISSUE9.md](VALIDATION-ISSUE9.md).

The issue-7 candidate, `1.35-gcf0.1.0-rc4-issue7`
(`sha256:d6acc3ebe9eb23323cfd37ef730c988f0ae2c0d51d7629b04ebe7bbd614778ab`, plugin
`90d3e253f2f837c6779b3c77aa5422f5a9bae117`), was selected before the issue-9 candidate; its record is
[VALIDATION-ISSUE7.md](VALIDATION-ISSUE7.md).

The previous image, `1.35-gcf0.1.0-rc4`, packages upstream MultiQC 1.35 and a separate
`gcf-multiqc==0.1.0rc4` extension. That artifact is identified by
`sha256:2c356684c03d24c11e63be5724d4f107c253eccd8be98c236952bd3df5435878`.
`gcf-workflows/docker.config` selects the reporting image; publishing a new
candidate alone does not switch BFQ or project reporting to it. The original
[adoption handoff](ADOPTION.md) and [rc4 validation record](VALIDATION-RC4.md)
describe the previous artifact.

The previous rc4 artifact passed seven-fixture integration acceptance, including
eight project and seven sequencing reports. That historical acceptance is not
manual acceptance of the issue-7, issue-9, issue-11 or issue-13 candidates.

The rc4 candidate preserves literal General Statistics text and sums BCL Convert
sample/lane metrics across multiple index rows. These defects were found during
functional comparisons with copied reference inputs. The candidate also retains
both FastQC paired mates and uses consistent lane labels across combined runs.

The Dockerfile pins the Python base digest, plugin commit and source archive
checksum. `requirements.lock` pins runtime and build-backend versions with
wheel hashes. Plotly 6.0.1 is deliberate: MultiQC 1.35's bundled Kaleido 0.2.1
cannot export flat figures with Plotly >=6.1. The lock is specific to Python
3.11/Linux amd64; resolve and test a separate lock before building another
architecture. Source lives in
[gcfntnu/gcf-multiqc](https://github.com/gcfntnu/gcf-multiqc/tree/implementation/upstream-1.35).

The image also installs `procps`, NSS/NSPR, Expat and DejaVu fonts for MultiQC's
flat-report renderer. These Debian packages come from the base distribution's
repositories; the release validation records their installed versions. The
Python wheel lock is not a lock of the Debian package repositories.

The command `multiqc` is on PATH, the existing logo remains at
`/opt/images/logo_ntnu.png`, and no forced entry point interferes with the
suite's Apptainer wrapper. This directory contains only public build inputs.
The allowlist in `.dockerignore` excludes local logs, outputs and private data.

## Build for evaluation

To evaluate another local rebuild, use a
new local tag so rebuilding cannot overwrite the published candidate:

```bash
docker build --platform linux/amd64 \
  -t gcf-multiqc:review-1 .
docker run --rm --network none gcf-multiqc:review-1 multiqc --version
docker image inspect gcf-multiqc:review-1 \
  --format '{{.Id}} {{index .Config.Labels "org.opencontainers.image.revision"}}'
```

The already-published artifact can be evaluated without rebuilding. A new local
build is a separate artifact: Debian package repositories are not frozen, so
it need not reproduce the published digest. Record which artifact was tested.

## Publish and select a release

Include the upstream MultiQC and GCF extension versions in the release tag. For another build
of the same versions, append the next numbered build revision. See the [GCF tag conventions](../README.md#tags).
Publish the new tag using the [publishing guide](../README.md#building-and-publishing).
Verify its registry digest with `docker buildx imagetools inspect` and record the tag and digest in the release PR.
Keep published release tags available for rollback.

Use the published tag in the workflow's `docker.config`. This example selects the small-RNA report candidate.

```yaml
docker:
  multiqc: gcfntnu/gcf-multiqc:1.35-gcf0.1.0-rc4-1
```

## Reporting-only validation

Use copied inputs and a new output directory. For example:

```bash
mkdir -p reports
docker run --rm --network none --user "$(id -u):$(id -g)" \
  -v "$PWD/copied-logs:/inputs:ro" -v "$PWD/reports:/output" \
  gcfntnu/gcf-multiqc:1.35-gcf0.1.0-rc4-1 \
  multiqc --strict --no-version-check --no-ai --no-megaqc-upload \
  -m fastp -m fastqc_rnaseq -m custom_content -o /output /inputs
```

The plugin repository holds synthetic tests for the ported modules, all seven
historical workflow report profiles, native sequencing-QC parsers and flat-image
export. Run those tests against the built image's installed package, using an
ephemeral test dependency directory, mounted read-only fixtures, no network and
an invocation-owned output directory. A read-only container also needs a private
writable `/tmp` mount for the bundled flat-image renderer. Do not copy the test corpus into the image.

The active acceptance set includes Parse and the current report families.
QIIME2 and legacy Cell Ranger mkfastq are deprecated for acceptance; STARsolo has
low priority. Their existing adapters remain installed for compatibility.

No scientific workflow, production configuration or GCF-suite integration test
belongs to the image build step. Later acceptance must compare the same copied
inputs and configuration with both engines, verify the server's Apptainer
wrapper, and review the suite adoption before merging or deployment. Existing
reports and reduced input examples from different datasets are not a matched
comparison pair. Keep private inputs, reports and evidence outside Git and image
build contexts.
