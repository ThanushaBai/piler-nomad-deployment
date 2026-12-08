job "piler-manticore-test" {
  datacenters = ["dc1"]
  type = "service"

  group "manticore" {
    network {
      port "sphinxql" {
        to = 9306
      }
      port "http" {
        to = 9308
      }
    }

    service {
      name = "piler-manticore"
      port = "sphinxql"
      provider = "consul"
    }

    task "manticore" {
      driver = "docker"

      config {
        image = "manticoresearch/manticore:latest"
        ports = ["sphinxql", "http"]
      }

      template {
        data = <<EOF
searchd {
    listen = 9306:mysql41
    listen = 9308:http
    log = /var/log/manticore/searchd.log
    query_log = /var/log/manticore/query.log
    pid_file = /var/run/manticore/searchd.pid
    data_dir = /var/lib/manticore
}
EOF
        destination = "local/manticore.conf"
      }

      resources {
        cpu    = 500
        memory = 512
      }
    }
  }
}
