job "piler-stack" {
  datacenters = ["dc1"]
  type        = "service"

  # ==========================================
  # 1. MARIADB GROUP
  # ==========================================
  group "mariadb" {
    network {
      mode = "host"
      port "db" { static = 3306 }
    }

    volume "mariadb_data" {
      type      = "host"
      source    = "mariadb_data"
      read_only = false
    }

    service {
      name         = "piler-db"
      port         = "db"
      provider     = "consul"
      address_mode = "host"
      check {
        type     = "tcp"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "mariadb" {
      driver = "docker"
      config {
        image        = "mariadb:11"
        network_mode = "host"
      }
      volume_mount {
        volume      = "mariadb_data"
        destination = "/var/lib/mysql"
        read_only   = false
      }
      env {
        MYSQL_DATABASE             = "piler"
        MYSQL_USER                 = "piler"
        MYSQL_RANDOM_ROOT_PASSWORD = "yes"
      }
      template {
        data = <<EOF
MYSQL_PASSWORD={{ with nomadVar "nomad/jobs/piler-stack" }}{{ .MYSQL_PASSWORD }}{{ end }}
EOF
        destination = "local/env"
        env         = true
        change_mode = "noop"
      }
      resources {
        cpu    = 500
        memory = 512
      }
    }
  }

  # ==========================================
  # 2. MANTICORE GROUP
  # ==========================================
  group "manticore" {
    network {
      mode = "host"
      port "sphinxql" { static = 9306 }
      port "mysql_ro" { static = 9307 }
    }

    volume "manticore_data" {
      type      = "host"
      source    = "manticore_data"
      read_only = false
    }

    service {
      name         = "piler-manticore"
      port         = "sphinxql"
      provider     = "consul"
      address_mode = "host"
      check {
        type     = "tcp"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "manticore" {
      driver = "docker"
      config {
        image        = "manticoresearch/manticore:25.0.0"
        network_mode = "host"
        ulimit {
          nofile = "65536:65536"
          nproc  = "65536:65536"
        }
      }
      volume_mount {
        volume      = "manticore_data"
        destination = "/var/lib/manticore"
        read_only   = false
      }
      resources {
        cpu    = 500
        memory = 768
      }
    }
  }

  # ==========================================
  # 3. MEMCACHED GROUP
  # ==========================================
  group "memcached" {
    network {
      mode = "host"
      port "memcached" { static = 11211 }
    }

    service {
      name         = "piler-memcached"
      port         = "memcached"
      provider     = "consul"
      address_mode = "host"
      check {
        type     = "tcp"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "memcached" {
      driver = "docker"
      config {
        image        = "memcached:alpine"
        network_mode = "host"
        ulimit {
          nofile = "65536:65536"
        }
      }
      resources {
        cpu    = 200
        memory = 128
      }
    }
  }

  # ==========================================
  # 4. PILER APPLICATION GROUP
  # ==========================================
  group "piler" {
    network {
      mode = "host"
      port "smtp" { static = 25 }
      port "http" { static = 8080 }
    }

    volume "piler_etc" {
      type      = "host"
      source    = "piler_etc"
      read_only = false
    }
    volume "piler_store" {
      type      = "host"
      source    = "piler_store"
      read_only = false
    }

    restart {
      attempts = 10
      interval = "10m"
      delay    = "15s"
      mode     = "delay"
    }

    update {
      min_healthy_time = "20s"
      healthy_deadline = "5m"
    }

    service {
      name         = "piler-smtp"
      port         = "smtp"
      provider     = "consul"
      address_mode = "host"
      check {
        type     = "tcp"
        interval = "10s"
        timeout  = "2s"
      }
    }

    service {
      name         = "piler-web"
      port         = "http"
      provider     = "consul"
      address_mode = "host"
      check {
        type     = "http"
        path     = "/"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "piler" {
      driver = "docker"

      config {
        image        = "sutoj/piler:1.4.9"
        network_mode = "host"
        entrypoint   = ["/bin/sh", "/usr/local/bin/piler-wrapper.sh"]
        mount {
          type     = "bind"
          source   = "/etc/piler-config/piler-wrapper.sh"
          target   = "/usr/local/bin/piler-wrapper.sh"
          readonly = true
        }
      }

      volume_mount {
        volume      = "piler_etc"
        destination = "/etc/piler"
      }
      volume_mount {
        volume      = "piler_store"
        destination = "/var/piler/store"
      }

      env {
        MYSQL_DATABASE = "piler"
        MYSQL_USER     = "piler"
        PILER_HOSTNAME = "piler.local"
        RT             = "1"
      }

      template {
        env         = true
        change_mode = "noop"
        destination = "local/env"
        data        = <<EOF
MYSQL_HOSTNAME={{ range service "piler-db" }}{{ .Address }}{{ end }}
MANTICORE_HOSTNAME={{ range service "piler-manticore" }}{{ .Address }}{{ end }}
MEMCACHED_HOSTNAME={{ range service "piler-memcached" }}{{ .Address }}{{ end }}
MYSQL_PASSWORD={{ with nomadVar "nomad/jobs/piler-stack" }}{{ .MYSQL_PASSWORD }}{{ end }}
EOF
      }

      resources {
        cpu    = 1000
        memory = 1024
      }
    }
  }
}
