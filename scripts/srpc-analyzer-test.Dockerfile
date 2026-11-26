# QA-only: satisfy cross-service validator imports using cached pinned packages.
# No application runtime image, dependency manifest or source is changed.
ARG VALIDATOR_IMAGE=swiftpress-services-file-validator:latest
ARG ANALYZER_IMAGE=swiftpress-unified-acceptance-20261115-analyzer:latest
FROM ${VALIDATOR_IMAGE} AS validator
FROM ${ANALYZER_IMAGE}
COPY --from=validator /usr/local/lib/python3.12/site-packages/docx /usr/local/lib/python3.12/site-packages/docx
COPY --from=validator /usr/local/lib/python3.12/site-packages/lxml /usr/local/lib/python3.12/site-packages/lxml
COPY --from=validator /usr/local/lib/python3.12/site-packages/PIL /usr/local/lib/python3.12/site-packages/PIL
COPY --from=validator /usr/local/lib/python3.12/site-packages/pillow.libs /usr/local/lib/python3.12/site-packages/pillow.libs
COPY --from=validator /usr/local/lib/python3.12/site-packages/pypdf /usr/local/lib/python3.12/site-packages/pypdf
