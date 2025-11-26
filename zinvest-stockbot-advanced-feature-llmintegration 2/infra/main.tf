terraform {
  required_providers {
    google = { source = "hashicorp/google" }
  }
  required_version = ">= 1.0"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "enable" {
  for_each = toset([
    "compute.googleapis.com",
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "redis.googleapis.com",
    "secretmanager.googleapis.com",
    "cloudkms.googleapis.com",
    "cloudbuild.googleapis.com",
    "iam.googleapis.com"
  ])
  service = each.key
  disable_on_destroy = false
}

resource "google_service_account" "app" {
  account_id   = "zinvest-app-sa"
  display_name = "Zinvest App Service Account"
}

resource "google_kms_key_ring" "kr" {
  name     = var.kms_key_ring
  location = var.region
}

resource "google_kms_crypto_key" "ck" {
  name            = var.kms_key_name
  key_ring        = google_kms_key_ring.kr.id
  rotation_period = "2592000s"
}

resource "google_sql_database_instance" "postgres" {
  name             = var.sql_instance_name
  database_version = "POSTGRES_15"
  region           = var.region

  settings {
    tier = var.sql_tier
    ip_configuration { ipv4_enabled = false }
  }
}

resource "google_sql_database" "db" {
  name     = var.sql_database_name
  instance = google_sql_database_instance.postgres.name
}

resource "google_redis_instance" "redis" {
  name           = var.redis_instance_name
  tier           = "BASIC"
  memory_size_gb = var.redis_memory_gb
  region         = var.region
  authorized_network = var.authorized_network
}

output "sql_instance_connection_name" {
  value = google_sql_database_instance.postgres.connection_name
}

output "kms_key_name" {
  value = google_kms_crypto_key.ck.id
}

output "redis_host" {
  value = google_redis_instance.redis.host
}
