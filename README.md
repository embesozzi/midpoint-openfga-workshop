# Identity Governance and Fine-Grained Authorization with midPoint and OpenFGA

A hands-on workshop exploring how Identity Governance and Administration (IGA) with [midPoint](https://evolveum.com/midpoint/) connects with Fine-Grained Authorization (FGA) using [OpenFGA](https://openfga.dev/).

midPoint manages identities, roles, and organizational assignments throughout their lifecycle. OpenFGA evaluates access decisions based on relationships between users, roles, groups, and resources. Those relationships still need governance: who grants them, who reviews them, and who removes them when a person changes role or leaves.

The integration connects these capabilities: identity assignments governed in midPoint are provisioned as relationship tuples in OpenFGA, keeping authorization aligned with changes in the identity lifecycle.

This workshop uses the TwoGenIdentity [midPoint OpenFGA Connector](https://github.com/embesozzi/midpoint-connector-openfga) to explore relationship provisioning, authorization checks, and reconciliation through a practical scenario.

## What you will do

1. Start midPoint and OpenFGA with three roles (`catalog-viewer`, `catalog-editor`, `catalog-admin`), one organization (`TwoGenIdentityLabs`), and two users (`anne` and `bob`).
2. Assign a role and an organization in midPoint, and see the corresponding relationships appear in OpenFGA.
3. Evaluate authorization decisions using OpenFGA.
4. Change OpenFGA relationships outside midPoint and observe reconciliation.
5. Unassign a role and verify that access is revoked in OpenFGA.

## Architecture

```mermaid
flowchart LR
    subgraph IGA["Identity Governance (IGA)"]
        MP["midPoint"]
        U["Users"]
        R["Roles"]
        O["Organizations"]
        MP --- U
        MP --- R
        MP --- O
    end

    C["OpenFGA Connector"]

    subgraph FGA["Fine-Grained Authorization (FGA)"]
        F["OpenFGA"]
        T["Relationship Tuples"]
        M["Authorization Model"]
        F --- T
        F --- M
    end

    MP --> C
    C --> F
```

midPoint governs identity assignments. The connector provisions and reconciles the corresponding relationships in OpenFGA, where they are evaluated to make authorization decisions.

## Authorization Model

OpenFGA uses the authorization model defined in [`openfga/model.dsl`](openfga/model.dsl):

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

The workshop uses two main relationships:

- `role#assignee`: users assigned to a role.
- `organization#member`: users belonging to an organization.

OpenFGA also resolves role inheritance. The assignees of a role include users assigned directly, users assigned to parent roles, and users belonging to groups associated with the role.

## Identity and Relationship Mapping

midPoint imports the workshop objects on startup from [`midpoint/post-initial-objects`](midpoint/post-initial-objects). Each object is identified in OpenFGA by its midPoint name. Only roles and organizations with the **OpenFGA Role** or **OpenFGA Organization** archetype are provisioned.

| midPoint | OpenFGA |
|---|---|
| Users `anne`, `bob` | `user:anne`, `user:bob` |
| Roles `catalog-viewer`, `catalog-editor`, `catalog-admin` (OpenFGA Role archetype) | `role:catalog-viewer`, `role:catalog-editor`, `role:catalog-admin` |
| Organization `TwoGenIdentityLabs` (OpenFGA Organization archetype) | `organization:TwoGenIdentityLabs` |
| User `anne` assigned role `catalog-admin` | `user:anne assignee role:catalog-admin` |
| User `anne` member of `TwoGenIdentityLabs` | `user:anne member organization:TwoGenIdentityLabs` |

midPoint is the source of truth for these relationships: reconciliation removes the ones it did not grant.

## Requirements

- Docker
- Docker Compose
- `make`
- `jq`

The workshop uses a released version of the connector, configured through `CONNECTOR_VERSION` in [`.env`](.env). The midPoint resource and archetypes ([`midpoint/post-initial-objects`](midpoint/post-initial-objects)) and the OpenFGA authorization model ([`openfga/model.dsl`](openfga/model.dsl)) are based on the connector's configuration. The workshop enables `allowFullSearch` so that the connector can reconcile the complete resource.

## Hands-on Workshop

The steps use `make` commands, which run [midpoint-cli](https://gitlab.com/alcibiade/midpoint-cli) and the [OpenFGA CLI](https://github.com/openfga/cli) to keep the lab simple. You can do the midPoint steps in the midPoint console as well: for example, open the user `anne` and add the role on her **Assignments** tab.

To follow the connector's operations during the exercises, run `make mp-logs` in another terminal once the workshop is up.

### 1. Start midPoint and OpenFGA

```shell
make up
```

- **midPoint:** http://localhost:8080/midpoint (username `administrator`, password `Secret.123`)
- **OpenFGA:** http://localhost:8090

### 2. Assign a role in midPoint

```shell
make mp-assign USER_NAME=anne ROLE_NAME=catalog-admin
```

### 3. Verify the relationship in OpenFGA

```shell
make openfga-tuples
# user:anne assignee role:catalog-admin

make openfga-check USER_NAME=anne ROLE_NAME=catalog-admin
# user:anne assignee role:catalog-admin: allowed
```

### 4. Assign an organization

```shell
make mp-assign USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
make openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
# user:anne member organization:TwoGenIdentityLabs: allowed
```

### 5. Reconcile an external change

```shell
make reconcile USER_NAME=anne ROLE_NAME=catalog-editor
# user:anne assignee role:catalog-editor is written in OpenFGA, then removed by reconciliation
```

Because the relationship was not granted through midPoint, reconciliation removes it from OpenFGA: midPoint remains the source of truth for governed assignments.

### 6. Revoke access

```shell
make mp-unassign USER_NAME=anne ROLE_NAME=catalog-admin
make openfga-check USER_NAME=anne ROLE_NAME=catalog-admin
# user:anne assignee role:catalog-admin: denied
```

### 7. Stop the workshop

```shell
make down
```

## Considerations

> [!CAUTION]
> This workshop is a demonstration for learning and evaluation only. It is not a production deployment. For the connector's limitations and deployment considerations, see its [considerations](https://github.com/embesozzi/midpoint-connector-openfga#considerations).

## License

Copyright (c) 2026 TwoGenIdentity. Licensed under the [MIT License](LICENSE).
