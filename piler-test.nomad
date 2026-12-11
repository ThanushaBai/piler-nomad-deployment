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
        entrypoint = ["/bin/sh", "/local/start-piler.sh"]
      }

      template {
        data = <<EOF
#!/bin/sh
# 1. Write the Nginx config with native Piler routing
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

    # THE COMPLETE SET OF REWRITES
    rewrite ^/search.php /index.php?route=search/search&type=simple last;
    rewrite ^/advanced.php /index.php?route=search/search&type=advanced last;
    rewrite ^/expert.php /index.php?route=search/search&type=expert last;
    rewrite ^/search-helper.php /index.php?route=search/helper last;
    rewrite ^/audit-helper.php /index.php?route=audit/helper last;
    rewrite ^/message.php /index.php?route=message/view last;
    rewrite ^/bulkrestore.php /index.php?route=message/bulkrestore last;
    rewrite ^/bulkremove.php /index.php?route=message/bulkremove last;
    rewrite ^/rejectremove.php /index.php?route=message/rejectremove last;
    rewrite ^/bulkpdf.php /index.php?route=message/bulkpdf last;
    rewrite ^/folders.php /index.php?route=folder/list last;
    rewrite ^/settings.php /index.php?route=user/settings last;
    rewrite ^/login.php /index.php?route=login/login last;
    rewrite ^/logout.php /index.php?route=login/logout last;
    rewrite ^/google.php /index.php?route=login/google last;
    rewrite ^/domain.php /index.php?route=domain/domain last;
    rewrite ^/ldap.php /index.php?route=ldap/list last;
    rewrite ^/customer.php /index.php?route=customer/list last;
    rewrite ^/retention.php /index.php?route=policy/retention last;
    rewrite ^/exclusion.php /index.php?route=policy/exclusion last;
    rewrite ^/legalhold.php /index.php?route=policy/legalhold last;
}
NGINX

# 2. Start the default Piler boot sequence in the background
/start.sh &

# 3. Wait for it to generate the PHP config, then fix the SITE_URL
sleep 5
echo "\$config['SITE_URL'] = 'http://172.18.245.202:8080/';" >> /etc/piler/config-site.php

# 4. Reload PHP to apply the new URL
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

      resources {
        cpu    = 500
        memory = 512
      }
    }
  }
}
