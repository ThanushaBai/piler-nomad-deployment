job "piler-app-test" {
  datacenters = ["dc1"]
  type        = "service"

  group "piler" {
    network {
      port "smtp" {
        static = 2525
        to     = 25
      }
      port "http" {
        static = 8080
        to     = 80
      }
    }

    service {
      name     = "piler-smtp"
      port     = "smtp"
      provider = "consul"
    }

    service {
      name     = "piler-web"
      port     = "http"
      provider = "consul"
    }

    task "piler" {
      driver = "docker"

      config {
        image = "sutoj/piler:1.4.9"
        ports = ["smtp", "http"]
      }

      env {
        MYSQL_HOSTNAME     = "172.18.245.202"
        MYSQL_DATABASE     = "piler"
        MYSQL_USER         = "piler"
        MYSQL_PASSWORD     = "temporary-test-password-123"
        MANTICORE_HOSTNAME = "172.18.245.202"
        MEMCACHED_HOSTNAME = "172.18.245.202"
        PILER_HOSTNAME     = "piler.local"
        RT                 = "1"
      }

      resources {
        cpu    = 500
        memory = 512
      }
    }
  }
}
