-- ==============================================================================
-- CampusFlow PostgreSQL Multi-Database Initialization Script
-- Target: dpw-p14-campusflow (PostgreSQL 16)
-- Executed automatically ONLY when the data volume is created (/docker-entrypoint-initdb.d).
--
-- Idempotent version: every statement checks first (\gexec), so this file can never
-- abort the first start of PostgreSQL, e.g. when POSTGRES_DB names one of these
-- databases. The passwords below are the .env.example defaults; the one-shot
-- service "postgres-init" (platform-init/postgres/init-campusflow-db.sh) runs on
-- EVERY start and re-syncs all roles/passwords from .env, creates missing objects
-- and applies the warehouse DDL - also on an existing volume.
-- ==============================================================================

-- 1. Airflow Orchestration Database & Role
SELECT 'CREATE ROLE airflow_user LOGIN PASSWORD ''rQ5vN8mX2wK9tL4yP7zB1cV6nH3sF0jT'''
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'airflow_user') \gexec
SELECT 'CREATE DATABASE airflow_db OWNER airflow_user'
 WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'airflow_db') \gexec
GRANT ALL PRIVILEGES ON DATABASE airflow_db TO airflow_user;

-- 2. Gitea Version Control Database & Role
SELECT 'CREATE ROLE gitea_user LOGIN PASSWORD ''gitea_secret123'''
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'gitea_user') \gexec
SELECT 'CREATE DATABASE gitea_db OWNER gitea_user'
 WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'gitea_db') \gexec
GRANT ALL PRIVILEGES ON DATABASE gitea_db TO gitea_user;

-- 3. Data Warehouse Analytics Database & Role
SELECT 'CREATE ROLE warehouse_user LOGIN PASSWORD ''warehouse_secret123'''
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'warehouse_user') \gexec
SELECT 'CREATE DATABASE warehouse_db OWNER warehouse_user'
 WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'warehouse_db') \gexec
GRANT ALL PRIVILEGES ON DATABASE warehouse_db TO warehouse_user;

-- 4. Isolated UAS experiment warehouse (experiments/run_fullstack.py, UAS-DATA-QUALITY)
SELECT 'CREATE DATABASE warehouse_exp_db OWNER warehouse_user'
 WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'warehouse_exp_db') \gexec
GRANT ALL PRIVILEGES ON DATABASE warehouse_exp_db TO warehouse_user;

-- Grant schema privileges in target databases
\c airflow_db
GRANT ALL ON SCHEMA public TO airflow_user;

\c gitea_db
GRANT ALL ON SCHEMA public TO gitea_user;

\c warehouse_db
GRANT ALL ON SCHEMA public TO warehouse_user;

\c warehouse_exp_db
GRANT ALL ON SCHEMA public TO warehouse_user;
