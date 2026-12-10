job "piler-memcached-test" {
  datacenters = ["dc1"]
  type        = "service"

  group "memcached" {
    network {
      mode = "host"
      port "memcached" {
        static = 11211
      }
    }

    service {
      name         = "piler-memcached"
      port         = "memcached"
      provider     = "consul"
      address_mode = "host"
    }

    task "memcached" {
      driver = "docker"

      config {
        image        = "memcached:alpine"
        network_mode = "host"
      }

      resources {
        cpu    = 200
        memory = 128
      }
    }
  }
}
