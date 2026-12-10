# Run "make" to list the commands. Settings (versions, URLs, credentials) are in .env.

include .env

.DEFAULT_GOAL := help

MIDPOINT_CLI_IMAGE := midpoint-cli:$(MIDPOINT_CLI_VERSION)
MIDPOINT_CLI := docker run --rm --network $(WORKSHOP_NETWORK) --env-file .env $(MIDPOINT_CLI_IMAGE)
FGA_CLI := docker run --rm --network $(WORKSHOP_NETWORK) --env-file .env openfga/cli:$(FGA_CLI_VERSION)
# OpenFGA gives the store a new id each time it is created: look it up by name
STORE_ID = $(shell $(FGA_CLI) store list | jq -r '.stores[] | select(.name=="midpoint") | .id')

# The user, and the role or organization (ORG_NAME=) the commands work on
USER_NAME ?= anne
ROLE_NAME ?= catalog-admin
ORG_NAME ?=
# The relation openfga-check checks on the org: member, or manager
ORG_RELATION ?= member

# What mp-assign and mp-unassign give to midpoint-cli: catalog-admin, or TwoGenIdentityLabs --org
MIDPOINT_ASSIGNMENT = $(if $(ORG_NAME),$(ORG_NAME) --org,$(ROLE_NAME))
# The relation and object openfga-check and reconcile use: assignee role:catalog-admin, or member organization:...
OPENFGA_RELATION = $(if $(ORG_NAME),$(ORG_RELATION) organization:$(ORG_NAME),assignee role:$(ROLE_NAME))

.PHONY: up
up: ## Start midPoint and OpenFGA with the connector release, and wait until midPoint is ready
	docker compose up -d --build
	docker build -q -t $(MIDPOINT_CLI_IMAGE) --build-arg MIDPOINT_CLI_VERSION=$(MIDPOINT_CLI_VERSION) midpoint-cli >/dev/null
	@echo "Waiting for midPoint ..."
	@until [ "$$(docker inspect -f '{{.State.Health.Status}}' midpoint 2>/dev/null)" = healthy ]; do sleep 5; done
	@# The connector logs its operations at ConnId's OK level, which is TRACE in midPoint
	$(MIDPOINT_CLI) log set com.twogenidentity.connectors.openfga TRACE
	@echo "midPoint: http://localhost:8080/midpoint ($(MIDPOINT_USERNAME) / $(MIDPOINT_PASSWORD))"
	@echo "OpenFGA:  http://localhost:8090"

.PHONY: down
down: ## Stop the workshop and delete its data
	docker compose down -v

.PHONY: mp-logs
mp-logs: ## Follow the connector's log in midPoint, and midPoint's errors (Ctrl-C to stop)
	@docker exec midpoint tail -n 0 -f /opt/midpoint/var/log/midpoint.log | grep --line-buffered -E 'twogenidentity| ERROR '

.PHONY: mp-assign
mp-assign: ## Assign a role or an org in midPoint: USER_NAME=anne ROLE_NAME=catalog-admin, or ORG_NAME=TwoGenIdentityLabs
	$(MIDPOINT_CLI) user assign $(USER_NAME) $(MIDPOINT_ASSIGNMENT)

.PHONY: mp-unassign
mp-unassign: ## Unassign a role or an org in midPoint: USER_NAME=anne ROLE_NAME=catalog-admin, or ORG_NAME=TwoGenIdentityLabs
	$(MIDPOINT_CLI) user unassign $(USER_NAME) $(MIDPOINT_ASSIGNMENT)

.PHONY: openfga-tuples
openfga-tuples: ## List the tuples in OpenFGA
	@$(FGA_CLI) tuple read --store-id $(STORE_ID) --max-pages 0 --output-format simple-json \
	  | jq -r 'if length == 0 then "(no tuples)" else .[] | "\(.user) \(.relation) \(.object)" end'

.PHONY: openfga-check
openfga-check: ## Check in OpenFGA whether the user has the role or org: USER_NAME=anne ROLE_NAME=catalog-admin, or ORG_NAME=TwoGenIdentityLabs [ORG_RELATION=manager]
	@$(FGA_CLI) query check --store-id $(STORE_ID) user:$(USER_NAME) $(OPENFGA_RELATION) \
	  | jq -r '"user:$(USER_NAME) $(OPENFGA_RELATION): \(if .allowed then "allowed" else "denied" end)"'

.PHONY: openfga-write
openfga-write: ## Write a tuple directly in OpenFGA, outside midPoint: USER_NAME=anne ROLE_NAME=catalog-editor, or ORG_NAME=<org>
	@$(FGA_CLI) tuple write --store-id $(STORE_ID) --on-duplicate ignore user:$(USER_NAME) $(OPENFGA_RELATION) >/dev/null
	@echo "Wrote user:$(USER_NAME) $(OPENFGA_RELATION) directly in OpenFGA"

.PHONY: reconcile
reconcile: ## Reconcile the OpenFGA resource in midPoint: removes the tuples midPoint did not grant
	@$(MIDPOINT_CLI) resource reconcile OpenFGA >/dev/null 2>&1
	@echo "Reconciled the OpenFGA resource in midPoint"

.PHONY: test
test: ## Smoke test against the running workshop: the README scenarios, checked in OpenFGA
	@# Scenario 1: Anne joins the catalog team
	$(MAKE) -s mp-assign USER_NAME=anne ROLE_NAME=catalog-viewer
	$(MAKE) -s mp-assign USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
	$(MAKE) -s openfga-check USER_NAME=anne ROLE_NAME=catalog-viewer | grep ': allowed'
	$(MAKE) -s openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs | grep ': allowed'
	@# Scenario 2: access granted directly in OpenFGA is removed by reconciliation
	$(MAKE) -s openfga-write USER_NAME=anne ROLE_NAME=catalog-editor
	$(MAKE) -s openfga-check USER_NAME=anne ROLE_NAME=catalog-editor | grep ': allowed'
	$(MAKE) -s reconcile
	$(MAKE) -s openfga-check USER_NAME=anne ROLE_NAME=catalog-editor | grep ': denied'
	@# Scenario 3: Bob gets the functional role catalog-manager
	$(MAKE) -s openfga-tuples | grep 'role:catalog-manager parent role:catalog-editor'
	$(MAKE) -s mp-assign USER_NAME=bob ROLE_NAME=catalog-manager
	$(MAKE) -s openfga-check USER_NAME=bob ROLE_NAME=catalog-manager | grep ': allowed'
	$(MAKE) -s openfga-check USER_NAME=bob ROLE_NAME=catalog-editor | grep ': allowed'
	$(MAKE) -s openfga-check USER_NAME=bob ROLE_NAME=catalog-viewer | grep ': allowed'
	$(MAKE) -s openfga-check USER_NAME=bob ROLE_NAME=catalog-admin | grep ': denied'
	@# Scenario 4: Carol manages TwoGenIdentityLabs (assigned as manager when midPoint starts); Anne is only a member
	$(MAKE) -s openfga-check USER_NAME=carol ORG_NAME=TwoGenIdentityLabs ORG_RELATION=manager | grep ': allowed'
	$(MAKE) -s openfga-check USER_NAME=carol ORG_NAME=TwoGenIdentityLabs | grep ': allowed'
	$(MAKE) -s openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs ORG_RELATION=manager | grep ': denied'
	@# Scenario 5: Anne leaves the catalog team
	$(MAKE) -s mp-unassign USER_NAME=anne ROLE_NAME=catalog-viewer
	$(MAKE) -s mp-unassign USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
	$(MAKE) -s openfga-check USER_NAME=anne ROLE_NAME=catalog-viewer | grep ': denied'
	$(MAKE) -s openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs | grep ': denied'
	@# Leave bob as he started, so that the test can run again
	$(MAKE) -s mp-unassign USER_NAME=bob ROLE_NAME=catalog-manager

.PHONY: help
help:
	@awk -F ':.*## ' '/^[a-z0-9-]+:.*## / {printf "%-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
