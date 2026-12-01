# midPoint with the OpenFGA connector (from its release) and the workshop's objects (versions in .env)
ARG MIDPOINT_VERSION
FROM evolveum/midpoint:${MIDPOINT_VERSION}-alpine

ARG CONNECTOR_VERSION
ARG CONNECTOR_RELEASE_URL
ADD ${CONNECTOR_RELEASE_URL}/v${CONNECTOR_VERSION}/connector-openfga-${CONNECTOR_VERSION}.jar /opt/midpoint-dirs-docker-entrypoint/icf-connectors/

# The OpenFGA resource and archetypes, roles, organization and users, imported when midPoint starts
COPY post-initial-objects/ /opt/midpoint-dirs-docker-entrypoint/post-initial-objects/
