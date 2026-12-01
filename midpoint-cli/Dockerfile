# midpoint-cli (https://gitlab.com/alcibiade/midpoint-cli, MIT): command line client for midPoint.
# Used by the demo's Makefile targets (built by make demo-up, version from .env)
FROM python:3.12-slim
ARG MIDPOINT_CLI_VERSION
RUN pip install --no-cache-dir midpoint-cli==${MIDPOINT_CLI_VERSION}
ENTRYPOINT ["midpoint-cli"]
