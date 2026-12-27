# TaskFlow on a single EC2 server

Simple, low-cost deployment: one EC2 instance runs the frontend, backend and Postgres
containers with docker compose, behind an Application Load Balancer that handles HTTPS.

| File | Purpose |
|---|---|
| `../../docker-compose.prod.yml` | Production stack (Postgres has no published port) |
| `../../.env.prod.example` | Template for the server-only `.env.prod` secrets file |
| `setup-ec2.sh` | EC2 user data: installs Docker, Compose, AWS CLI, swap (Ubuntu 24.04) |
| `backup-to-s3.sh` | `pg_dump` the database and upload it to S3 (run nightly by cron) |
| `restore-from-s3.sh` | Restore a backup from S3 (asks for confirmation) |

Daily use on the server (`sudo -i`, then `cd /opt/taskflow`):

```bash
alias dc='docker compose -f docker-compose.prod.yml --env-file .env.prod'
dc ps                  # status
dc logs --tail 100 api # backend logs
git pull && dc up -d --build && docker image prune -f   # deploy a new version
```

Security group for the instance: inbound 80 and 8080 from the load balancer's security
group only. No SSH: connect with AWS Systems Manager Session Manager.
