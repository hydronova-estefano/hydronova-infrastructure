# 1. Configure the Required Providers
terraform {
  required_version = ">= 1.9.4"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0" # Keeps you on the stable 4.x release line
    }
  }
}


variable "resource_group_name" {
  description = "testing-env-hydronova"
  type        = string
}
    
variable "location" {
  description = "East US"
  type        = string
}


//Resource Group
resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
}


//Static Web Apps
resource "azurerm_static_web_app" "client-web-app" {
  name                = "client-web-app"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_tier            = "Free"
  sku_size            = "F1"

  app_settings = {
    "SOME_KEY" = "some-value"
  }
}

resource "azurerm_static_web_app" "product-spa" {
  name                = "product-spa"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_tier            = "Free"
  sku_size            = "F1"

  app_settings = {
    "EXPO_PUBLIC_API_BASE_URL" = "https://api.example.com"
  }
}

//backend APIs

resource "azurerm_container_group" "hydronova-backend" {
  name                = "hydronova-backend"
  location            = var.location
  resource_group_name = var.resource_group_name
  ip_address_type     = "Public"
  dns_name_label      = "aci-label"
  os_type             = "Linux"

  container {
    name   = "hydroponics-postgres"
    image  = "postgres:latest"
    cpu    = "0.5"
    memory = "1.5"

    ports {
      port     = 5432
      protocol = "TCP"
    }

    environment_variables = {
      POSTGRES_USER     = "admin"
      POSTGRES_PASSWORD = "password"
      POSTGRES_DB       = "hydronova"
    }

    
  }

  container {
    name   = ""
    image  = "mcr.microsoft.com/azuredocs/aci-tutorial-sidecar"
    cpu    = "0.5"
    memory = "1.5"
  }

  tags = {
    environment = "testing"
  }
}