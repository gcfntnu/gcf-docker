# MultiQC issue-13 candidate validation

6 December 2026. This candidate packages gcf-multiqc `main` at the merge of
[gcf-multiqc PR 14](https://github.com/gcfntnu/gcf-multiqc/pull/14)
([issue 13](https://github.com/gcfntnu/gcf-multiqc/issues/13)):

- **`gcf_smallrna`** (new, selected explicitly): the gcf-workflows small-RNA report from the per-sample report logs (`<sample>.smallrna.json`, log version 1) that the workflow's export writes from the route's MuData object ([gcf-workflows#664](https://github.com/gcfntnu/gcf-workflows/issues/664)).
  - Both routes, UNITAS and biocore 2.0, get the same sections:
    - General Statistics: miRNA reads, % miRNA, % no annotation, # miRNAs, % top 10 miRNAs, and spike-ins;
    - RNA classes;
    - read lengths by class, when the logs carry them.
  - Invalid logs stop the run, also without `--strict`. Logs are found by file name, and a file of that name without the tag is invalid.
- **`gcf_smallrna_cutadapt`:** names the kit reagent oligos (`gcf_reagent_oligos`, [gcf-workflows#380](https://github.com/gcfntnu/gcf-workflows/issues/380)).

Everything else is unchanged from the issue-11 candidate. In particular, `unitas.py` is byte-identical.

## Artifact

| Item | Value |
| --- | --- |
| Candidate tag | `gcfntnu/gcf-multiqc:1.35-gcf0.1.0-rc4-issue13` |
| Registry digest | `sha256:9d2e71e09127b48bc93b31d2fe37f89088f523c9af22b93aadf3e7e375963766` |
| Tested image ID | `sha256:1daa5f7b0c7986abc34a8483b1be02b8ac01e60ab77c3dca11b51a9334da58c3` |
| Platform | Linux amd64 |
| Plugin source | `95a9a3b74859fc2ce45ecc83960aa9247c257b4d` |
| Source archive SHA256 | `c5ea885d80d198a811a0e59171c04236ee8291062979217402594d4c9b85eea0` |
| Engine / extension / Plotly | MultiQC 1.35 / gcf-multiqc 0.1.0rc4 / Plotly 6.0.1 |
| Python | 3.11.18 |
| Image-recipe base | `a4017820d3cf8063d0199a5217b09113b37260fe` (`master`) |

The Python base digest and `requirements.lock` are unchanged. The plugin's only packaging change is the new
`gcf_smallrna` entry point; its dependencies are the same. The installed files are equal to the pinned source:

- `gcf_multiqc/modules/smallrna.py`: SHA256 `21819dd119b2d908f95a4c96591aef2935da4d73cc4fd11d18c2b7ee96083013`;
- `gcf_multiqc/modules/smallrna_cutadapt.py`: SHA256 `d324d0d688e59836a432d204c140b7fc9de0230071c2de8cc0b592b1cac7a233`;
- `gcf_multiqc/modules/unitas.py`: SHA256 `16c8325b12806e03ed2898b57d6f65176a9fc998e1ea65970a9459973451c98c` (as in issue 11);
- `gcf_multiqc/hooks.py`: SHA256 `4646274fe74023a379ca3917417568ae55ebf011a8952a0485ca2d5ff2ee26a3`;
- `gcf_multiqc/input_errors.py`: SHA256 `b9c9f86c247be460f12d3f8aad7c44c5ecc2510f33cc2d16f0b8ad20fcf7a6e0`;
- `gcf_multiqc/search_patterns.yaml`: SHA256 `3b95b1b6d9dfb64dc018f623ce847d83128e61a619ca75f18178f9f04e2223a9`.

## Checks performed

- **Build:** run locally with `docker build --platform linux/amd64 --progress=plain -t
  gcfntnu/gcf-multiqc:1.35-gcf0.1.0-rc4-issue13 gcf-multiqc` from the recipe repository root. BuildKit enforced the source archive checksum, which was the same on two independent downloads.
- **Contents:**
  - `python -m pip check` passed inside the image.
  - The engine, plugin and Plotly versions, the module entry points (`gcf_smallrna` among them), the hooks (`before_config`, `config_loaded`, `before_modules`, `after_modules`), the module hashes and the OCI revision and version labels were verified.
- **Plugin tests:** all **196 plugin tests passed inside the built image** (201 s). The tests imported the installed package.
  - The pinned archive's `tests/` were mounted read-only.
  - The image ran as a non-root user, with no network, a read-only root filesystem and an invocation-owned writable `/tmp`.
  - Test-only pytest 8.4.2, pluggy 1.7.0 and iniconfig 2.3.1 were mounted externally.
- **Render:** all runs used the image as Apptainer runs it: non-root, no network, a read-only root filesystem, a writable `/tmp` only, inputs mounted read-only, and no `--strict`. Every run exited 0.
  - **Plugin fixtures** (`tests/fixtures/smallrna/{unitas,biocore}`, `-m gcf_smallrna`):
    - both samples in General Statistics;
    - the RNA class plot;
    - both read-length plots: by class, and within each class.
  - **Synthetic mouse chr19 dataset** (2 samples): report logs from the gcf-workflows#664 export for each route (UNITAS, biocore 2.0) and each trim route (cutadapt, fastp). These logs carry no lengths yet.
    - The logs alone (`-m gcf_smallrna`): every sample in General Statistics and the class plot, for all four combinations.
    - The delivered report folder, with `-m gcf_smallrna_cutadapt -m fastqc -m gcf_smallrna` (cutadapt) or `-m fastp -m fastqc -m gcf_smallrna` (fastp): the small-RNA, trim and FastQC rows line up for both samples.
  - **Three public equimolar-pool TruSeq libraries** (Giraldez et al. 2018; SRA SRR5234303, SRR5234307, SRR5234321), logs from both routes with the merged cutadapt reports (`-m gcf_smallrna_cutadapt -m gcf_smallrna`): all three samples in both modules.
  - **UNITAS's own output** from the chr19 run (`-m unitas`): the annotation and length plots, so the unchanged module still loads.
- **Invalid input:** one chr19 log was given a wrong tag and rendered with the cutadapt and FastQC reports, as the workflow renders it. The run exited 1 with `gcf_smallrna: invalid input: …: not tagged …`, and no report was written.
  - With `gcf_smallrna` as the only module, a wrong tag also exits 1 and writes no report. There, MultiQC stops on "no analysis results" before the hook prints its message.
- **Pulled artifact:** the image pulled by its registry digest ran `multiqc --version` (1.35) non-root with a read-only root filesystem.

The image was published only under its new candidate tag. Existing tags and `latest` were not changed.

## Handoff

Tracked in [gcf-multiqc issue 13](https://github.com/gcfntnu/gcf-multiqc/issues/13).
A separate gcf-workflows change selects this digest in `docker.config` and the module in the small-RNA report
([gcf-workflows#667](https://github.com/gcfntnu/gcf-workflows/issues/667)). Production promotion and server integration
remain separate steps.
