job "piler-manticore-test" {
  datacenters = ["dc1"]
  type        = "service"

  group "manticore" {
    network {
      mode = "host"
      port "sphinxql" {
        static = 9306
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
        image        = "manticoresearch/manticore:latest"
        network_mode = "host"
      }

      resources {
        cpu    = 500
        memory = 512
      }
    }
  }
}
