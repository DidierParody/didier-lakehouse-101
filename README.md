# didier-lakehouse-101

A small, low-cost data lakehouse on AWS for retail data. It's built with Terraform and deployed by GitHub Actions.

It pulls two sources into an S3 lakehouse (`landing → bronze → silver → gold`), catalogs them with Glue, and makes them queryable through Athena:

- **Google Drive**: catalog spreadsheets and batch ("lote") folders, copied incrementally by a Lambda.
- **Neon Postgres**: every table of the `retail` schema, extracted to Parquet by a Glue job.

## Architecture

```
                    ┌──────────────── Step Functions: lakehouse pipeline ────────────────┐
                    │  RecordRunStarted ─► Ingest (parallel) ─► RecordRunSucceeded/Failed │
                    └─────────────┬──────────────────────────────┬───────────────────────┘
                                  │                              │
                   Lambda ingest_drive                 Glue job extract_neon
     Google Drive ─► landing/catalogos/, lotes/   Neon (JDBC, SSL) ─► landing/neon/<table>/
                                  │                    ingest_date=<day>/ (Parquet)
                     S3 event (*.xlsx)
                                  ▼
                   Lambda xlsx_to_csv ─► CSV next to each .xlsx (one per sheet)

  DynamoDB pipeline-state table: run/task audit records + the Drive changes cursor
  Glue Data Catalog + crawlers per layer  ─►  Athena workgroup (1 GiB scan cap per query)
```

| Component | What it does |
|---|---|
| `src/lambdas/ingest_drive` | Syncs Drive files to `landing/`. It's incremental: it saves the Drive changes cursor in DynamoDB and moves it forward only after every copy succeeds. |
| `src/lambdas/xlsx_to_csv` | Runs on an S3 trigger for `landing/**.xlsx` and writes one CSV per sheet. |
| `src/jobs/extract_neon` | Glue (Spark) job that copies a Postgres schema to Parquet. It's idempotent for each pipeline run: an extract that already succeeded is skipped. |
| `orchestration/step-functions` | ASL definition of the pipeline. Every run and task is written to the state table. |
| DynamoDB `didier-lakehouse-<env>-pipeline-state-table` | Single table holding `PIPELINE_RUN`, `TASK_RUN` and `SOURCE_STATE` items, with a GSI to list the runs of a pipeline. |
| Secrets Manager | Neon credentials and the GCP service account key. No credential is passed as a job argument. |
| AWS Budgets | Alerts when monthly spend for each environment passes 10 USD and 20 USD. |

`to_bronze`, `to_silver`, `to_gold` and `load_serving` are defined as Glue jobs, but their code isn't written yet. The state machine runs only the ingest stage for now.

## Repository layout

```
.github/workflows/      terraform-plan.yml (PRs) and terraform-apply.yml (push)
infrastructure/terraform/
  main.tf               calls one module per service
  locals.tf             naming convention, tags, bucket names
  modules/              s3, secrets, dynamodb, glue, lambda, step_functions, athena, budgets
                        (each service module owns its IAM role, in iam.tf)
  environments/         dev/ and prod/ backend + tfvars
orchestration/step-functions/definitions/   lakehouse_pipeline.asl.json
scripts/package.sh      builds dist/ (Glue scripts, JDBC jar, Lambda zips)
src/
  jobs/<job>/           Glue job scripts
  lambdas/<name>/       Lambda handlers + pinned requirements.txt
  shared/               code shared by jobs and Lambdas
tests/unit/             pytest tests (moto for DynamoDB)
docs/                   architecture, data dictionary, pipeline docs
```

## Naming convention

Every resource is named `didier-lakehouse-<env>-<component>-<type>`. dev and prod share one AWS account, so the environment is part of every name.

| Type suffix | Example |
|---|---|
| `lambda` | `didier-lakehouse-dev-ingest-drive-lambda` |
| `job`, `crawler`, `connection` (Glue) | `didier-lakehouse-dev-extract-neon-job`, `didier-lakehouse-dev-landing-crawler`, `didier-lakehouse-dev-neon-connection` |
| `sfn` | `didier-lakehouse-dev-pipeline-sfn` |
| `table` | `didier-lakehouse-dev-pipeline-state-table` |
| `athena-workgroup` | `didier-lakehouse-dev-athena-workgroup` |
| `role`, `policy` | `didier-lakehouse-dev-glue-role`, `didier-lakehouse-dev-glue-policy` |
| `budget` | `didier-lakehouse-dev-monthly-budget` |
| `bucket` | `didier-lakehouse-dev-data-bucket-<account>` |

- S3 buckets add the account ID to stay globally unique: `didier-lakehouse-<env>-scripts-bucket-<account>` and `didier-lakehouse-<env>-data-bucket-<account>`.
- Glue catalog databases use underscores, because Athena rejects hyphens: `didier_lakehouse_<env>_<layer>`.
- Secrets use the Secrets Manager path style: `didier-lakehouse/<env>/<name>`.

## Environments and CI/CD

| Branch | Environment | Workflow |
|---|---|---|
| PR into `dev` / `main` | dev / prod | `terraform-plan`: runs `fmt` check, packages, validates, plans, and posts the plan as a PR comment |
| push to `dev` | dev | `terraform-apply`: packages, applies, and uploads the Glue scripts to S3 |
| push to `main` | prod | `terraform-apply` (after the `dev → main` PR is merged) |

GitHub Actions signs in to AWS with **OIDC** (no stored keys). Secrets come from the GitHub environments `dev` and `prod`:

- `NEON_DB_CREDENTIALS`: JSON `{"host","port","dbname","username","password"}`
- `GCP_SERVICE_ACCOUNT_KEY`: the service account key file (JSON). The Drive folders must be shared with that account.

Both are ephemeral, write-only Terraform variables, so they never appear in the plan or the state. The repo and its logs are public, so the JDBC URL is masked in the logs.

The Terraform state bucket, the GitHub OIDC role and the GitHub environments were created once with the CLI. They are **not** managed by this Terraform.

## Local development

Requires Terraform 1.12, Python 3.13 and bash (Git Bash works on Windows).

```bash
# Build dist/ (needed before terraform validate/plan: Terraform hashes the Lambda zips)
bash scripts/package.sh

# Unit tests
pip install pytest moto boto3 openpyxl
pytest tests/unit

# Plan against dev (needs AWS credentials for the account)
cd infrastructure/terraform
terraform init -backend-config=environments/dev/backend.hcl
terraform plan -var-file=environments/dev/terraform.tfvars
```

A local plan also needs `TF_VAR_neon_jdbc_url` (`jdbc:postgresql://<host>:<port>/<dbname>?sslmode=require`).

## Running the pipeline

Start an execution of `didier-lakehouse-<env>-pipeline-sfn` from the Step Functions console, or with `aws stepfunctions start-execution --state-machine-arn "$(terraform output -raw state_machine_arn)"`. The execution name becomes the `run_id`, so if you restart a run with the same name, ingests that already succeeded are skipped. To ingest other Drive batches, invoke `didier-lakehouse-<env>-ingest-drive-lambda` with `{"lotes": ["lote_02"]}`. The default comes from the Lambda's `LOTES` environment variable.

## Cost controls

- Glue reads the Neon connection through the API instead of attaching it to a VPC, which avoids a NAT gateway (about 32 USD/month).
- Athena stops any query that scans more than 1 GiB, and its result files expire after 7 days.
- S3 lifecycle rules: `landing` moves to Glacier after 30 days; `bronze`, `silver` and `gold` move to Standard-IA. Old object versions expire after 90 days.
- DynamoDB runs on-demand. Each environment has a monthly budget with alerts at 10 USD and 20 USD.
