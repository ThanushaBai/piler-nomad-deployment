job "piler-app-test" {
  datacenters = ["dc1"]
  type        = "service"

  group "piler" {
    network {
      mode = "host"
      port "smtp" { static = 25 }
      port "http" { static = 8080 }
    }

    service {
      name         = "piler-smtp"
      port         = "smtp"
      provider     = "consul"
      address_mode = "host"
    }

    service {
      name         = "piler-web"
      port         = "http"
      provider     = "consul"
      address_mode = "host"
    }

    task "piler" {
      driver = "docker"
      config {
        image        = "sutoj/piler:1.4.9"
        network_mode = "host"
        
        # Replace localhost mapping so PHP connects to the Docker Gateway
        entrypoint = [
          "sh", "-c",
          "sed -i 's/127.0.0.1/172.17.0.1/g' /etc/hosts && /start.sh"
        ]
        
        mounts = [
          {
            type     = "bind"
            source   = "/etc/piler-config/piler-nginx.conf"
            target   = "/etc/piler/piler-nginx.conf"
            readonly = true
          }
        ]
      }

      env {
        MYSQL_HOSTNAME     = "172.17.0.1"
        MYSQL_DATABASE     = "piler"
        MYSQL_USER         = "piler"
        MYSQL_PASSWORD     = "temporary-test-password-123"
        MANTICORE_HOSTNAME = "172.17.0.1"
        MEMCACHED_HOSTNAME = "172.17.0.1"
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
