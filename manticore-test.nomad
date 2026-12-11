job "piler-manticore-test" {
  datacenters = ["dc1"]
  type        = "service"

  group "manticore" {
    network {
      port "sphinxql" {
        static = 9306
        to     = 9306
      }
      port "sphinxql_ro" {
        static = 9307
        to     = 9307
      }
    }

    service {
      name         = "piler-manticore"
      port         = "sphinxql"
      provider     = "consul"
      address_mode = "host"
    }

    task "manticore" {
      driver = "docker"

      config {
        image = "manticoresearch/manticore:25.0.0"
        ports = ["sphinxql", "sphinxql_ro"]
        mounts = [
          {
            type     = "bind"
            source   = "/etc/piler-config/manticore.conf"
            target   = "/etc/manticoresearch/manticore.conf"
          },
          {
            type   = "volume"
            source = "piler_manticore"
            target = "/var/lib/manticore"
          }
        ]
      }

      resources {
        cpu    = 500
        memory = 512
      }
    }
  }
}
