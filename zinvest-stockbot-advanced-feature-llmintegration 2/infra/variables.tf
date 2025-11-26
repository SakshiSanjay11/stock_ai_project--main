variable "project_id" { type = string }
variable "region" { type = string, default = "asia-south1" }
variable "kms_key_ring" { type = string, default = "zinvest-keyring" }
variable "kms_key_name" { type = string, default = "zinvest-key" }
variable "sql_instance_name" { type = string, default = "zinvest-postgres" }
variable "sql_database_name" { type = string, default = "zinvest_db" }
variable "sql_tier" { type = string, default = "db-f1-micro" }
variable "redis_instance_name" { type = string, default = "zinvest-redis" }
variable "redis_memory_gb" { type = number, default = 1 }
variable "authorized_network" { type = string, default = null }
