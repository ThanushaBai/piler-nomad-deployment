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
    service {
      name         = "piler-db"
      port         = "db"
      provider     = "consul"
      address_mode = "host"
    }
    task "mariadb" {
      driver = "docker"
      config {
        image        = "mariadb:11"
        network_mode = "host"
      }
      env {
        MYSQL_DATABASE             = "piler"
        MYSQL_USER                 = "piler"
        MYSQL_PASSWORD             = "temporary-test-password-123" # Not upstream password
        MYSQL_RANDOM_ROOT_PASSWORD = "yes"
      }
      resources { cpu = 500, memory = 512 }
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
      resources { cpu = 500, memory = 512 }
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
    }
    task "memcached" {
      driver = "docker"
      config {
        image        = "memcached:alpine"
        network_mode = "host"
      }
      resources { cpu = 200, memory = 128 }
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

    # Wait for all three backends to be running before starting Piler
    depends_on = ["mariadb", "manticore", "memcached"]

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
        entrypoint   = ["/bin/sh", "/local/start-piler.sh"]
      }

      # This template fixes the Nginx routing and SITE_URL permanently
      template {
        data = <<EOF
#!/bin/sh
cat << 'NGINX' > /etc/piler/piler-nginx.conf
server {
    listen 8080 default_server;
    server_name _;
    root /var/piler/www;
    index index.php;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }
    location ~ \.php$ {
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_pass unix:/run/php/php8.5-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
    }
    rewrite ^/search.php /index.php?route=search/search&type=simple last;
    rewrite ^/search-helper.php /index.php?route=search/helper last;
    rewrite ^/audit-helper.php /index.php?route=audit/helper last;
    rewrite ^/message.php /index.php?route=message/view last;
    rewrite ^/login.php /index.php?route=login/login last;
    rewrite ^/logout.php /index.php?route=login/logout last;
}
NGINX
/start.sh &
sleep 5
echo "\$config['SITE_URL'] = 'http://172.18.245.202:8080/';" >> /etc/piler/config-site.php
pkill -USR2 php-fpm
wait
EOF
        destination = "local/start-piler.sh"
        perms       = "755"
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
      resources { cpu = 500, memory = 512 }
    }
  }
}
