# Default workflow image

The recipe drops the direct peppy dependency for the production cutover in
gcfntnu/gcf-workflows#610. The published image and its packages.txt inventory
remain the baseline for the first integration test. The completed small-RNA
benchmark and its dedicated CI environment are independent.

## Before publication

1. After separate release approval, select a fresh numbered build revision
   following the repository tag conventions. Update the build marker and
   recipe comments for that revision.
2. Build from the declared base. Check the full solver result and pip
   dependencies for peppy. Confirm the remaining Dockerfile smoke imports,
   command checks and conda startup. Investigate any transitive installation.
3. Exercise project format 1 with the matched host reader and sheet rule,
   then run the report adapter in the candidate image. Verify the report
   headers, text IDs, literal annotations and numerical descriptor formatting.
4. Regenerate packages.txt from the actual build using the export procedure
   in env.yml. Review dependency changes and record the tested versions.
5. Publish under the approved fresh tag, record its registry digest in the
   release PR, then link a separate workflow PR selecting the published tag
   in docker.config. Verify the affected targets with that selection.
