# midPoint + OpenFGA workshop

Hands-on workshop: govern fine-grained authorization in [OpenFGA](https://openfga.dev/) with identity governance in [midPoint](https://evolveum.com/midpoint/).

## Overview

Fine-grained authorization platforms such as OpenFGA, based on Google's Zanzibar, decide whether a user may act on a resource from relationships: *anne is an assignee of the role catalog-admin*. Applications and APIs ask OpenFGA for those decisions at runtime. The relationships themselves still need governance: who grants them, on which policy, who reviews them, and who removes them when a person changes role or leaves.

In this workshop, midPoint is the source of truth for who should have which access. The [midPoint connector for OpenFGA](https://github.com/embesozzi/midpoint-connector-openfga) turns midPoint's role assignments and organization memberships into OpenFGA relationships, and reconciliation removes the ones midPoint did not grant.

```mermaid
flowchart LR
    midpoint["midPoint (IGA)<br/>Identity Governance<br/>Users · Roles · Organizations"]
    connector["OpenFGA Connector<br/>Provisioning & Synchronization"]
    openfga["OpenFGA (Authorization)<br/>Authorization Model<br/>Object Types & Relations<br/>Relationship Tuples"]

    midpoint --> connector --> openfga
```

This workshop is part of [TwoGenIdentity](https://twogenidentity.com) Research, exploring how identity governance with midPoint and fine-grained authorization with OpenFGA can work together.

### What you will do

1. Start midPoint and OpenFGA, with the roles `catalog-viewer`, `catalog-editor`, `catalog-admin`, the organization `TwoGenIdentityLabs` and the users `anne` and `bob`.
2. Assign a role and an organization in midPoint, and see the relationships appear in OpenFGA.
3. Change OpenFGA behind midPoint's back, and watch reconciliation correct it.
4. Unassign the role, and see the access revoked in OpenFGA.

## Authorization model

OpenFGA uses the connector's model ([openfga/model.dsl](openfga/model.dsl)):

```
model
  schema 1.1

type user

type group
  relations
    define assignee: [user]

type organization
  relations
    define member: [user]

type role
  relations
    define assignee: [user] or assignee from parent or assignee from parent_group
    define parent: [role]
    define parent_group: [group]
```

The workshop uses `role#assignee` and `organization#member`. OpenFGA also resolves inheritance: the assignees of a role include the assignees of its parent roles and the members of the groups that have the role.

## Mapping

midPoint imports the workshop's objects on start ([midpoint/post-initial-objects](midpoint/post-initial-objects)). Each object is identified in OpenFGA by its midPoint name:

| midPoint | OpenFGA |
|---|---|
| User `anne`, `bob` | `user:anne`, `user:bob` |
| Role with the **OpenFGA Role** archetype: `catalog-viewer`, `catalog-editor`, `catalog-admin` | `role:catalog-viewer`, `role:catalog-editor`, `role:catalog-admin` |
| Org with the **OpenFGA Organization** archetype: `TwoGenIdentityLabs` | `organization:TwoGenIdentityLabs` |
| anne is assigned the role `catalog-admin` | `user:anne assignee role:catalog-admin` |
| anne is a member of the org `TwoGenIdentityLabs` | `user:anne member organization:TwoGenIdentityLabs` |

midPoint owns these relationships: reconciliation removes the ones it did not grant.

## Requirements

Docker, `make` and `jq`. The workshop uses a release of the connector (`CONNECTOR_VERSION` in [.env](.env)). Its midPoint resource and archetypes ([midpoint/post-initial-objects](midpoint/post-initial-objects)) and OpenFGA model ([openfga/model.dsl](openfga/model.dsl)) are copies of the connector's `config`, with `allowFullSearch` enabled so that the workshop can reconcile the whole resource.

## 1. Start midPoint and OpenFGA

```shell
make up
```

midPoint: http://localhost:8080/midpoint (`administrator` / `Secret.123`). OpenFGA: http://localhost:8090.

## 2. Assign a role in midPoint

```shell
make mp-assign USER_NAME=anne ROLE_NAME=catalog-admin
```

## 3. Check it in OpenFGA

```shell
make openfga-tuples
# user:anne assignee role:catalog-admin

make openfga-check USER_NAME=anne ROLE_NAME=catalog-admin
# user:anne assignee role:catalog-admin: allowed
```

## 4. Assign an organization

```shell
make mp-assign USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
make openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
# user:anne member organization:TwoGenIdentityLabs: allowed
```

## 5. Reconcile a change made outside midPoint

```shell
make reconcile USER_NAME=anne ROLE_NAME=catalog-editor
# user:anne assignee role:catalog-editor is written in OpenFGA, then removed by midPoint
```

## 6. Unassign and stop

```shell
make mp-unassign USER_NAME=anne ROLE_NAME=catalog-admin
make openfga-check USER_NAME=anne ROLE_NAME=catalog-admin
# user:anne assignee role:catalog-admin: denied

make down
```

To follow what the connector does, run `make mp-logs` in another terminal.

## Considerations

> [!CAUTION]
> This workshop is a demo, for learning and evaluation only: it is not a production setup. For the connector, see its [considerations](https://github.com/embesozzi/midpoint-connector-openfga#considerations).

## License

Copyright (c) 2026 TwoGenIdentity. Licensed under the [MIT License](LICENSE).
