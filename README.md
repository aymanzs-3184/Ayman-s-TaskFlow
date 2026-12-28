# TaskFlow

**A full-stack Kanban task manager: React on the front, Spring Boot and PostgreSQL behind it, deployed on AWS with HTTPS.**

Create tasks, assign them to teammates and drag them across **To Do → In Progress → Done**. A Team view shows everyone's workload at a glance.

**Live:** https://aymans-taskflow.online

![Java](https://img.shields.io/badge/Java-21-orange)
![Spring Boot](https://img.shields.io/badge/Spring%20Boot-3.5-6DB33F)
![React](https://img.shields.io/badge/React-19-61DAFB)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-336791)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED)
![AWS](https://img.shields.io/badge/AWS-EC2%20%2B%20ALB-FF9900)

<!-- Add a screenshot of the board here, e.g.  ![TaskFlow board](docs/board.png) -->

---

## Contents

- [Features](#features)
- [Tech stack](#tech-stack)
- [Architecture](#architecture)
- [Deployment on AWS](#deployment-on-aws)
- [Run it locally](#run-it-locally)
- [Project structure](#project-structure)
- [API reference](#api-reference)
- [Known limitations and roadmap](#known-limitations-and-roadmap)
- [About](#about)

---

## Features

- **Accounts**: register and log in; passwords are hashed with BCrypt and sessions use JWTs
- **Kanban board** with three columns; **drag and drop** a card to change its status. The card moves instantly and snaps back if the server rejects the change
- **Create tasks** with a title, priority and an optional assignee picked from the team
- **My Tasks**: the tasks assigned to you, filterable by status
- **Team**: every user with their number of tasks in each status
- **Protected pages**: logged-out users are sent to the login page, and an expired session signs you out automatically
- **Paginated API**: the task list is returned page by page, newest first

---

## Tech stack

| Layer | Technology |
|---|---|
| Frontend | React 19, Vite 8, Tailwind CSS 4, React Router 7, Axios, dnd-kit, React Compiler |
| Backend | Java 21, Spring Boot 3.5 (Web, Security, Data JPA, Validation, Actuator), jjwt, Lombok, Maven |
| Database | PostgreSQL 16 |
| Containers | Docker (multi-stage builds), Docker Compose, nginx |
| Cloud | AWS EC2, Application Load Balancer, Certificate Manager, S3, IAM, Systems Manager |
| DNS | Hostinger |

---

## Architecture

### How it is deployed

```mermaid
flowchart LR
    user(["User's browser"])
    dns["Hostinger DNS<br/>aymans-taskflow.online"]

    subgraph aws ["AWS · Sydney (ap-southeast-2)"]
        alb["Application Load Balancer<br/>HTTPS 443 · ACM certificate<br/>HTTP 80 → 301 to HTTPS"]

        subgraph ec2 ["EC2 t3.small · Ubuntu 24.04 · Docker Compose"]
            fe["frontend<br/>nginx + React build<br/>port 80"]
            api["api<br/>Spring Boot<br/>port 8080"]
            db[("postgres 16<br/>no public port")]
        end

        ebs[("Encrypted EBS disk<br/>pgdata volume")]
        s3[("S3 bucket<br/>nightly backups")]
    end

    user -- "1 · look up domain" --> dns
    user -- "2 · HTTPS" --> alb
    alb -- "/*" --> fe
    alb -- "/api/*" --> api
    api -- "JDBC" --> db
    db --- ebs
    db -. "pg_dump every night" .-> s3
```

One EC2 server runs the three containers. Only the load balancer is reachable from the internet: it holds the TLS certificate and sends `/api/*` to the backend and everything else to the frontend, so the browser sees a single origin and needs no CORS.

### How a request flows through the code

```mermaid
flowchart LR
    ui["React page<br/>e.g. drag a card"] --> axios["Axios client<br/>adds Bearer JWT"]
    axios --> filter["JwtAuthFilter<br/>checks signature + expiry"]
    filter --> ctrl["Controller<br/>@Valid request DTO"]
    ctrl --> svc["Service<br/>business rules"]
    svc --> repo["Repository<br/>Spring Data JPA"]
    repo --> pg[("PostgreSQL")]
```

A request with a missing or invalid token is rejected with 401 at the filter, before any business code runs. Responses travel back as DTOs, so entities and password hashes never leave the API.

---

## Deployment on AWS

TaskFlow runs on a deliberately simple, low-cost setup: **one EC2 server with Docker Compose behind an Application Load Balancer**. It costs about **US$54 a month** in Sydney.

### Decisions and why

| Decision | Why | Trade-off accepted |
|---|---|---|
| **One EC2 server running Docker Compose** | Runs the same three containers as local development, so there are no surprises between environments. Simple to understand and debug | A single point of failure; deploys cause about a minute of downtime |
| **Application Load Balancer for HTTPS** | Terminates TLS with a free, auto-renewing ACM certificate (TLS 1.2/1.3 only); redirects HTTP to HTTPS; health-checks both containers; routes by path | About US$20 a month, the largest single cost |
| **Path-based routing on one domain** | `/api/*` → backend, everything else → frontend. One origin means no CORS and one certificate | |
| **Security groups chained by reference** | The server accepts ports 80 and 8080 **only from the load balancer's security group**; its public IP answers nothing | |
| **No SSH: AWS Systems Manager Session Manager** | No port 22 open and no SSH keys to lose; access is controlled and logged by IAM | |
| **Postgres in a container on an encrypted EBS volume** | Same database setup as local, at no extra cost | Backups are my job, not AWS's |
| **Nightly `pg_dump` to a private, versioned S3 bucket** | Off-server copies kept 30 days; restoring is one script (`deploy/ec2/restore-from-s3.sh`) | Up to 24 hours of data could be lost |
| **IAM role on the server, not access keys** | Temporary credentials that rotate automatically; the role can only read and write one folder of one bucket | |
| **IMDSv2 only, termination protection, encrypted disk** | Blocks credential theft through the metadata service; prevents deleting the database by accident | |
| **Secrets in a server-only `.env.prod`** (`chmod 600`) | Never in Git or in the images | AWS Secrets Manager would add rotation and an audit trail |
| **DNS at Hostinger** | The domain is registered there; a CNAME on the root (stored as ALIAS) points at the load balancer, and `www` redirects to the main address | |
| **Sydney region** | Lowest latency for Australian users; data stays in Australia | |

### Security in short

HTTPS only (HTTP redirects with a 301) · TLS 1.2/1.3 · only the load balancer can reach the server · no SSH · Postgres not exposed outside Docker · BCrypt password hashing · stateless JWT authentication · input validation on every request body · containers run as non-root users · Content Security Policy, HSTS and other security headers from nginx · encrypted disk and backups · least-privilege IAM role.

### What would change at scale

With real users I would move the database to **Amazon RDS** first (automatic backups with point-in-time restore, patching, Multi-AZ failover), then run the containers on **ECS Fargate** for rolling, zero-downtime deploys and self-healing tasks. That production-grade design is written up in Terraform in [`infra/terraform`](infra/terraform), with its guide in [`infra/README.md`](infra/README.md).

The EC2 setup scripts and step-by-step notes are in [`deploy/ec2`](deploy/ec2).

---

## Run it locally

> All commands below say **which folder to run them in**. On Windows, use Git Bash or PowerShell; PowerShell variants are noted where they differ.

### Option A: Docker (recommended, one command)

**Prerequisite:** [Docker Desktop](https://www.docker.com/products/docker-desktop).

**1. Clone** (any folder):

```bash
git clone https://github.com/aymanzs-3184/Ayman-s-TaskFlow.git
cd Ayman-s-TaskFlow
```

**2. Create your `.env`** (repo root):

```bash
cp .env.example .env          # PowerShell: Copy-Item .env.example .env
```

Then edit `.env`. Generate the JWT secret with `openssl rand -base64 64` (Git Bash has `openssl`). Never commit `.env`.

**3. Start everything** (repo root):

```bash
docker compose up --build
```

The first build takes a few minutes while Maven and npm download dependencies.

| Service | URL |
|---|---|
| App | http://localhost |
| API | http://localhost:8080 |
| Postgres | localhost:5432 (bound to your machine only) |

**Stop** (repo root): `docker compose down` keeps the data; `docker compose down -v` deletes the database.

### Option B: without Docker (for day-to-day development)

**Prerequisites:** Java 21, Node.js 22 or newer, PostgreSQL 16 running on your machine.

**1. Create the database** (in psql or pgAdmin):

```sql
CREATE USER taskflow_user WITH PASSWORD 'choose-a-password';
CREATE DATABASE taskflowdb OWNER taskflow_user;
```

**2. Configure the backend.** Create `psr stack backend/api/src/main/resources/application-local.properties` (gitignored):

```properties
SPRING_DATASOURCE_URL=jdbc:postgresql://localhost:5432/taskflowdb
SPRING_DATASOURCE_USERNAME=taskflow_user
SPRING_DATASOURCE_PASSWORD=choose-a-password
JWT_SECRET=<output of: openssl rand -base64 64>
JWT_EXPIRATION=86400000
```

**3. Run the backend** (folder `psr stack backend/api`):

```bash
cd "psr stack backend/api"
./mvnw spring-boot:run        # PowerShell: .\mvnw.cmd spring-boot:run
```

The API starts on http://localhost:8080 using the `local` profile. Tests: `./mvnw test`.

**4. Run the frontend** (folder `psr stack frontend/tutorial-task-manager`, in a second terminal):

```bash
cd "psr stack frontend/tutorial-task-manager"
npm install
echo "VITE_API_URL=http://localhost:8080" > .env.development   # PowerShell: create this file in your editor instead
npm run dev
```

Open http://localhost:5173. Other scripts: `npm run build`, `npm run lint`.

### Environment variables

| Variable | Used by | Example |
|---|---|---|
| `POSTGRES_DB` | Postgres container | `taskflowdb` |
| `SPRING_DATASOURCE_URL` | API | `jdbc:postgresql://postgres:5432/taskflowdb` (Docker) · `jdbc:postgresql://localhost:5432/taskflowdb` (no Docker) |
| `SPRING_DATASOURCE_USERNAME` | API, Postgres | `taskflow_user` |
| `SPRING_DATASOURCE_PASSWORD` | API, Postgres | a strong password |
| `JWT_SECRET` | API | output of `openssl rand -base64 64` (Base64, at least 256 bits) |
| `JWT_EXPIRATION` | API | `86400000` (24 hours, in ms) |
| `VITE_API_URL` | Frontend build | `http://localhost:8080` locally; empty in production (same origin) |
| `ALLOWED_ORIGIN_VERCEL` | API (CORS) | the production site's URL, e.g. `https://aymans-taskflow.online` |

---

## Project structure

```
Ayman-s-TaskFlow/
├── docker-compose.yml          # Local stack: frontend, api, postgres
├── docker-compose.prod.yml     # Production stack for the EC2 server
├── .env.example                # Template for local .env
├── .env.prod.example           # Template for the server's .env.prod
├── deploy/ec2/                 # EC2 setup, backup and restore scripts
├── infra/terraform/            # Alternative production design: ECS Fargate + RDS
├── .github/workflows/          # CI: tests on every push (deploy job only for the ECS design)
├── psr stack backend/api/      # Spring Boot API
│   └── src/main/java/com/taskflow/api/
│       ├── controller/         # REST endpoints
│       ├── service/            # Business logic
│       ├── repository/         # Spring Data JPA
│       ├── model/              # JPA entities: User, Task
│       ├── dto/                # Request and response objects
│       └── security/           # JWT filter, JWT service, security config
└── psr stack frontend/tutorial-task-manager/   # React app
    └── src/
        ├── api/                # Axios client and per-resource services
        ├── components/         # Task card, modal, sidebar, route guard...
        ├── context/            # AuthContext
        └── pages/              # Board, My Tasks, Team
```

---

## API reference

All endpoints except `/api/auth/**` need an `Authorization: Bearer <token>` header.

| Method | Path | Description |
|---|---|---|
| POST | `/api/auth/register` | Create an account, returns a JWT |
| POST | `/api/auth/login` | Log in, returns a JWT |
| GET | `/api/tasks?page=0&size=20` | Tasks, paginated, newest first |
| GET | `/api/tasks/{id}` | One task |
| POST | `/api/tasks` | Create a task |
| PATCH | `/api/tasks/{id}/status` | Change a task's status |
| DELETE | `/api/tasks/{id}` | Delete a task |
| GET | `/api/tasks/my` | Tasks assigned to the logged-in user |
| GET | `/api/users` | Users with task counts per status |

---

## Known limitations and roadmap

- [ ] Save task descriptions (the form sends them; the backend doesn't store them yet) and record who created each task
- [ ] Ownership checks so users can only change their own tasks; an admin role
- [ ] Unit and API tests (JUnit 5, Mockito, MockMvc, Testcontainers)
- [ ] Flyway migrations instead of Hibernate `ddl-auto=update`
- [ ] Status and priority as enums instead of free text
- [ ] Move the JWT from `localStorage` to an HttpOnly cookie
- [ ] Upgrade to Spring Boot 4.1
- [ ] Delete button in the UI; cap the page size on `/api/tasks`

---

## About

Built by **Ayman** ([@aymanzs-3184](https://github.com/aymanzs-3184)) as a structured learning project to work through every layer of a modern web app, from React and Tailwind to Spring Security, JWT, PostgreSQL, Docker and AWS, using Claude as an AI tutor along the way.
