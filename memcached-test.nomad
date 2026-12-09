job "piler-memcached-test" {
  datacenters = ["dc1"]
  type = "service"

  group "memcached" {
    network {
      port "memcached" {
        static = 11211
        to = 11211
      }
    }

    service {
      name = "piler-memcached"
      port = "memcached"
      provider = "consul"
    }

    task "memcached" {
      driver = "docker"

      config {
        image = "memcached:alpine"
        ports = ["memcached"]
      }

      resources {
        cpu    = 200
        memory = 128
      }
    }
  }
}
