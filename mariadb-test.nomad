job "piler-mariadb-test" {
  datacenters = ["dc1"]
  type        = "service"

  group "mariadb" {
    network {
      port "db" { static = 3306 }
    }

    service {
      name         = "piler-db"
      port         = "db"
      provider     = "consul"
      address_mode = "host"
    }

    task "mariadb" {
      driver = "docker"
      config {
        image = "mariadb:11"
        ports = ["db"]
      }
      env {
        MYSQL_DATABASE             = "piler"
        MYSQL_USER                 = "piler"
        MYSQL_PASSWORD             = "temporary-test-password-123"
        MYSQL_RANDOM_ROOT_PASSWORD = "yes"
      }
      resources {
        cpu    = 500
        memory = 512
      }
    }
  }
}
