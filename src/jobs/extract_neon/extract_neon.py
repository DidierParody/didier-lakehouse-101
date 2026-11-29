"""Glue job: copy every table of a Neon schema to the lakehouse landing zone as Parquet.

    s3://<lakehouse_bucket>/landing/neon/<table>/ingest_date=<UTC date>/

The JDBC URL and the secret with username/password come from the Glue connection,
so no credential is ever passed as a job argument. A rerun on the same day overwrites
that day's folder, so retries are safe.

Job arguments: --neon_connection  --lakehouse_bucket  --schema
"""
import json
import sys
from datetime import datetime, timezone


def jdbc_options(connection, secret):
    """Spark JDBC options from a glue.get_connection() Connection and its secret."""
    return {
        "url": connection["ConnectionProperties"]["JDBC_CONNECTION_URL"],
        "user": secret["username"],
        "password": secret["password"],
        "driver": "org.postgresql.Driver",
        # Without a fetchsize the Postgres driver loads the whole table into memory
        "fetchsize": "10000",
    }


def quote_ident(name):
    return '"' + name.replace('"', '""') + '"'


def quote_literal(value):
    return "'" + value.replace("'", "''") + "'"


def list_tables(spark, opts, schema):
    query = (
        "select table_name from information_schema.tables "
        f"where table_schema = {quote_literal(schema)} and table_type = 'BASE TABLE' order by 1"
    )
    return [r.table_name for r in spark.read.format("jdbc").options(**opts).option("query", query).load().collect()]


def extract(spark, opts, schema, landing_root, day):
    """Copies each table to <landing_root>/<table>/ingest_date=<day>/. Returns the tables copied."""
    tables = list_tables(spark, opts, schema)
    if not tables:
        raise RuntimeError(f"no tables found in schema {schema!r}")

    failed = []
    for table in tables:
        path = f"{landing_root}/{table}/ingest_date={day}/"
        try:
            # shortcut: one JDBC partition per table (fine at ~2.4M rows); add partitionColumn/numPartitions if tables grow
            df = spark.read.format("jdbc").options(**opts).option("dbtable", f"{quote_ident(schema)}.{quote_ident(table)}").load()
            df.write.mode("overwrite").parquet(path)
            print(f"extracted {schema}.{table} -> {path}")
        except Exception as e:  # keep going so one bad table doesn't block the rest
            print(f"FAILED {schema}.{table}: {e}", file=sys.stderr)
            failed.append(table)

    if failed:
        raise RuntimeError(f"{len(failed)} of {len(tables)} tables failed: {', '.join(failed)}")
    return tables


def main():
    import boto3
    from awsglue.context import GlueContext
    from awsglue.job import Job
    from awsglue.utils import getResolvedOptions
    from pyspark.context import SparkContext

    args = getResolvedOptions(sys.argv, ["JOB_NAME", "neon_connection", "lakehouse_bucket", "schema"])
    glue_context = GlueContext(SparkContext.getOrCreate())
    job = Job(glue_context)
    job.init(args["JOB_NAME"], args)

    connection = boto3.client("glue").get_connection(Name=args["neon_connection"], HidePassword=False)["Connection"]
    secret_id = connection["ConnectionProperties"]["SECRET_ID"]
    secret = json.loads(boto3.client("secretsmanager").get_secret_value(SecretId=secret_id)["SecretString"])

    day = datetime.now(timezone.utc).date().isoformat()
    extract(glue_context.spark_session, jdbc_options(connection, secret), args["schema"],
            f"s3://{args['lakehouse_bucket']}/landing/neon", day)
    job.commit()


if __name__ == "__main__":
    main()
