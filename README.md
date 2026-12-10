# Identity Governance and Fine-Grained Authorization with midPoint and OpenFGA

A hands-on workshop exploring how Identity Governance and Administration (IGA) with Evolveum [midPoint](https://evolveum.com/midpoint/) connects with Fine-Grained Authorization (FGA) using [OpenFGA](https://openfga.dev/).

midPoint manages identities, roles, and organizational assignments throughout their lifecycle. OpenFGA evaluates access decisions based on relationships between users, roles, groups, and resources. Those relationships still need governance: who grants them, who reviews them, and who removes them when a person changes role or leaves.

The integration connects these capabilities: identity assignments governed in midPoint are provisioned as relationship tuples in OpenFGA, keeping authorization aligned with changes in the identity lifecycle.

This workshop uses the TwoGenIdentity [midPoint OpenFGA Connector](https://github.com/embesozzi/midpoint-connector-openfga) to explore relationship provisioning, authorization checks, and reconciliation through a practical scenario.

## What you will do

Start midPoint and OpenFGA with three roles (`catalog-viewer`, `catalog-editor`, `catalog-admin`), a functional role (`catalog-manager`) that includes `catalog-viewer` and `catalog-editor`, one organization (`TwoGenIdentityLabs`) managed by `carol`, and three users (`anne`, `bob` and `carol`). Then run five scenarios:

1. **Join a team:** midPoint provisions Anne's role and organization to OpenFGA.
2. **Access granted outside governance:** reconciliation removes a relationship written directly in OpenFGA.
3. **Functional role:** midPoint assigns Bob one role, and OpenFGA resolves the roles it includes.
4. **Organization manager:** midPoint's manager of an organization is its manager in OpenFGA.
5. **Leave a team:** midPoint revokes Anne's access in OpenFGA.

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
    define manager: [user]

type role
  relations
    define assignee: [user] or assignee from parent or assignee from parent_group
    define parent: [role]
    define parent_group: [group]
```

The workshop uses three main relationships:

- `role#assignee`: users assigned to a role.
- `organization#member`: users belonging to an organization.
- `organization#manager`: users managing an organization.

OpenFGA also resolves role inheritance. The assignees of a role include users assigned directly, users assigned to parent roles, and users belonging to groups associated with the role.

## Identity and Relationship Mapping

midPoint imports the workshop objects on startup. Each object is identified in OpenFGA by its midPoint name. Only roles and organizations with the **OpenFGA Role** or **OpenFGA Organization** archetype are provisioned.

| midPoint | OpenFGA |
|---|---|
| Users `anne`, `bob`, `carol` | `user:anne`, `user:bob`, `user:carol` |
| Roles `catalog-viewer`, `catalog-editor`, `catalog-admin`, `catalog-manager` (OpenFGA Role archetype) | `role:catalog-viewer`, `role:catalog-editor`, `role:catalog-admin`, `role:catalog-manager` |
| Roles `catalog-viewer` and `catalog-editor` assigned the role `catalog-manager` (role hierarchy) | `role:catalog-manager parent role:catalog-viewer`, `role:catalog-manager parent role:catalog-editor` |
| Organization `TwoGenIdentityLabs` (OpenFGA Organization archetype) | `organization:TwoGenIdentityLabs` |
| User `anne` assigned role `catalog-viewer` | `user:anne assignee role:catalog-viewer` |
| User `anne` member of `TwoGenIdentityLabs` | `user:anne member organization:TwoGenIdentityLabs` |
| User `carol` manager of `TwoGenIdentityLabs` (relation `org:manager`) | `user:carol manager organization:TwoGenIdentityLabs`, and `member` too |

midPoint is the source of truth for these relationships: reconciliation removes the ones it did not grant.

## Requirements

- Docker
- Docker Compose
- `make`
- `jq`

The workshop uses a released version of the connector, configured through `CONNECTOR_VERSION` in [`.env`](.env).

## Hands-on Workshop

The scenarios use `make` commands, which run `midPoint CLI` and the `OpenFGA CLI` to keep the lab simple. You can do the midPoint steps in the midPoint console as well: for example, open the user `anne` and add the role on her **Assignments** tab.

### Start the workshop

```shell
make up
```

- **midPoint:** http://localhost:8080/midpoint (username `administrator`, password `Secret.123`)
- **OpenFGA:** http://localhost:8090

To follow the connector's operations during the scenarios, run `make mp-logs` in another terminal. The role hierarchy is written while midPoint imports the workshop objects, before the connector's logging is enabled; the changes you make afterwards appear in the log.

### Scenarios

Run the scenarios in order: scenario 2 uses Anne's access from scenario 1, and scenario 5 revokes it.

#### Target state

After scenario 4, before Anne leaves in scenario 5, midPoint and OpenFGA hold the same relationships.

**In midPoint (IGA):** assignments. A role assigned the role `catalog-manager` becomes part of it.

```mermaid
flowchart LR
    ANNE["Anne"]
    BOB["Bob"]
    CAROL["Carol"]
    ORG["TwoGenIdentityLabs"]
    MANAGER["catalog-manager"]
    EDITOR["catalog-editor"]
    VIEWER["catalog-viewer"]
    ADMIN["catalog-admin"]

    ANNE -->|assigned| VIEWER
    ANNE -->|member| ORG
    CAROL -->|manager| ORG
    BOB -->|assigned| MANAGER
    EDITOR -->|assigned| MANAGER
    VIEWER -->|assigned| MANAGER

    classDef user fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef role fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef org fill:#fef3c7,stroke:#d97706,color:#78350f
    class ANNE,BOB,CAROL user
    class MANAGER,EDITOR,VIEWER,ADMIN role
    class ORG org
```

**In OpenFGA (FGA):** tuples, read as `<user> <relation> <object>`. The dotted lines are not stored: OpenFGA derives them through `parent` when it checks.

```mermaid
flowchart LR
    ANNE["user:anne"]
    BOB["user:bob"]
    CAROL["user:carol"]
    ORG["organization:TwoGenIdentityLabs"]
    MANAGER["role:catalog-manager"]
    EDITOR["role:catalog-editor"]
    VIEWER["role:catalog-viewer"]
    ADMIN["role:catalog-admin"]

    ANNE -->|assignee| VIEWER
    ANNE -->|member| ORG
    CAROL -->|member, manager| ORG
    BOB -->|assignee| MANAGER
    MANAGER -->|parent| EDITOR
    MANAGER -->|parent| VIEWER
    BOB -.->|assignee, inherited| EDITOR
    BOB -.->|assignee, inherited| VIEWER

    classDef user fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef role fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef org fill:#fef3c7,stroke:#d97706,color:#78350f
    class ANNE,BOB,CAROL user
    class MANAGER,EDITOR,VIEWER,ADMIN role
    class ORG org
```

Nobody holds `role:catalog-admin`, so OpenFGA denies it to everyone. The `catalog-editor` tuple written directly in OpenFGA in scenario 2 is not there: reconciliation removed it.

<details>
<summary><b>Scenario 1: Join a team and provision access</b>: OpenFGA allows Anne as catalog-viewer</summary>

**Business context**

Anne joins the catalog team. She needs to view the catalog, with the `catalog-viewer` role, and membership in the `TwoGenIdentityLabs` organization.

**Execute**

Assign the role and the organization in midPoint:

```shell
make mp-assign USER_NAME=anne ROLE_NAME=catalog-viewer
make mp-assign USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
```

**Verify**

```shell
make openfga-check USER_NAME=anne ROLE_NAME=catalog-viewer
make openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
```

**Expected result**

```text
user:anne assignee role:catalog-viewer: allowed
user:anne member organization:TwoGenIdentityLabs: allowed
```

midPoint wrote both relationship tuples in OpenFGA; nobody changed OpenFGA by hand. `make openfga-tuples` lists them.

**What this demonstrates:** midPoint is the governance authority: its role assignments and organization memberships become OpenFGA relationships.

</details>

<details>
<summary><b>Scenario 2: Access granted outside governance</b>: reconciliation removes it from OpenFGA</summary>

**Business context**

An application administrator bypasses the governance process and grants Anne `catalog-editor` directly in OpenFGA. midPoint never assigned or approved that access.

**Execute and verify**

1. Grant the access directly in OpenFGA:

   ```shell
   make openfga-write USER_NAME=anne ROLE_NAME=catalog-editor
   ```

2. Check it:

   ```shell
   make openfga-check USER_NAME=anne ROLE_NAME=catalog-editor
   ```

   ```text
   user:anne assignee role:catalog-editor: allowed
   ```

3. Reconcile the OpenFGA resource in midPoint:

   ```shell
   make reconcile
   ```

4. Check it again:

   ```shell
   make openfga-check USER_NAME=anne ROLE_NAME=catalog-editor
   ```

**Expected result**

```text
user:anne assignee role:catalog-editor: denied
```

Reconciliation removed the relationship midPoint did not grant. Anne keeps `catalog-viewer`, which midPoint granted in scenario 1.

**What this demonstrates:** reconciliation enforces governance: midPoint is the source of truth, and relationships that do not match its assignments are removed.

</details>

<details>
<summary><b>Scenario 3: Functional role and inherited access</b>: OpenFGA resolves the roles catalog-manager includes</summary>

**Business context**

Bob becomes catalog manager. Instead of assigning him several roles, the organization assigns him one functional role: `catalog-manager`, which includes `catalog-viewer` and `catalog-editor`.

The hierarchy is already in place: in midPoint, `catalog-viewer` and `catalog-editor` are assigned `catalog-manager`, and OpenFGA has the `parent` relationships:

```shell
make openfga-tuples
# role:catalog-manager parent role:catalog-editor
# role:catalog-manager parent role:catalog-viewer
```

**Execute**

Assign only the functional role to Bob in midPoint:

```shell
make mp-assign USER_NAME=bob ROLE_NAME=catalog-manager
```

**Verify**

```shell
make openfga-check USER_NAME=bob ROLE_NAME=catalog-manager
make openfga-check USER_NAME=bob ROLE_NAME=catalog-editor
make openfga-check USER_NAME=bob ROLE_NAME=catalog-viewer
make openfga-check USER_NAME=bob ROLE_NAME=catalog-admin
```

**Expected result**

```text
user:bob assignee role:catalog-manager: allowed
user:bob assignee role:catalog-editor: allowed
user:bob assignee role:catalog-viewer: allowed
user:bob assignee role:catalog-admin: denied
```

midPoint wrote one tuple for Bob (`user:bob assignee role:catalog-manager`); OpenFGA resolves `catalog-editor` and `catalog-viewer` through the hierarchy. In midPoint, Bob has `catalog-manager` only.

**What this demonstrates:** midPoint governs the functional role assignment, and OpenFGA evaluates the inherited access.

</details>

<details>
<summary><b>Scenario 4: Organization manager</b>: OpenFGA allows Carol as manager of TwoGenIdentityLabs</summary>

**Business context**

Carol manages the `TwoGenIdentityLabs` organization. Applications need to know who manages it, for example to let her administer it, while members such as Anne must not get that access.

In midPoint, Carol is already assigned to `TwoGenIdentityLabs` with the relation **Manager** (`org:manager`). In the console: user `carol`, **Assignments** tab.

**Verify**

```shell
make openfga-check USER_NAME=carol ORG_NAME=TwoGenIdentityLabs ORG_RELATION=manager
make openfga-check USER_NAME=carol ORG_NAME=TwoGenIdentityLabs
make openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs ORG_RELATION=manager
```

**Expected result**

```text
user:carol manager organization:TwoGenIdentityLabs: allowed
user:carol member organization:TwoGenIdentityLabs: allowed
user:anne manager organization:TwoGenIdentityLabs: denied
```

midPoint wrote `manager` for Carol, and `member` as well, since a manager is also a member in midPoint. Anne is only a member.

**What this demonstrates:** midPoint's organization relations reach OpenFGA: who manages an organization is governed in midPoint and checked in OpenFGA.

</details>

<details>
<summary><b>Scenario 5: Leave a team and revoke access</b>: OpenFGA denies Anne</summary>

**Business context**

Anne leaves the catalog team. Her role and her organization membership must be revoked.

**Execute**

Unassign the role and the organization in midPoint:

```shell
make mp-unassign USER_NAME=anne ROLE_NAME=catalog-viewer
make mp-unassign USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
```

**Verify**

```shell
make openfga-check USER_NAME=anne ROLE_NAME=catalog-viewer
make openfga-check USER_NAME=anne ORG_NAME=TwoGenIdentityLabs
```

**Expected result**

```text
user:anne assignee role:catalog-viewer: denied
user:anne member organization:TwoGenIdentityLabs: denied
```

midPoint removed both relationship tuples from OpenFGA.

**What this demonstrates:** identity lifecycle changes in midPoint reach fine-grained authorization: access is revoked as soon as it is no longer assigned.

</details>

### Clean up

```shell
make down
```

## Considerations

> [!CAUTION]
> This workshop is a demonstration for learning and evaluation only. It is not a production deployment. For the connector's limitations and deployment considerations, see its [considerations](https://github.com/embesozzi/midpoint-connector-openfga#considerations).

## License

Copyright (c) 2026 TwoGenIdentity. Licensed under the [MIT License](LICENSE).
