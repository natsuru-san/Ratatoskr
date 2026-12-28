# Configuration description
## The part contains a description of each element of the DB-configuration.

  The configuration is the same as YAML and describes by tables rolled from the Liquibase. First table is `unit`:

  | Column                 | Type          | Example value              | Description                                                                                                                                                                          |
  |------------------------|---------------|----------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
  | name                   | VARCHAR(64)   | My unit                    | Describes a unit name to getting necessary configuration linked to the unit name. Note, the name must be equal with `ratatoskr.db.unitName` value otherwise the config won't be work |
  | licence                | TEXT          | PERSONAL                   | The valid license encoded as a Base64-string                                                                                                                                         |
  | alert_telegram_token   | TEXT          | 123456789                  | The Telegram token for a bot to sending alerts. If emply the Telegram alerting will be disabled                                                                                      |
  | alert_telegram_chat_id | TEXT          | 54321                      | The Telegram chat id for a channel where alerts are collected. If emply the Telegram alerting will be disabled                                                                       |
  | alert_interval_seconds | INT        | 300                      | Interval in seconds for sending periodic connection statistics. Zero disables periodic stats alerts. Renamed in-place from `alert_successful` BOOLEAN in v7.1.0 |
  | alert_rest_template    | TEXT          | { %s }                     | A user defined template with '%s' for custom alerting                                                                                                                                |
  | alert_spread_type      | VARCHAR(8)    | telegram                   | Type of alerting. Available options are 'telegram', 'rest' or 'none'                                                                                                                 |
  | alert_rest_url         | VARCHAR(4096) | `http://exapmle.com/alert` | URL for the 'rest' alerting. Doesn't have any influence if user chose 'telegram' or 'none'                                                                                           |
  | alert_buffer_size      | INT           | 100                        | The buffer size for alerts                                                                                                                                                           |
  | graceful_time_seconds  | INT           | 60                         | The time in seconds for graceful shutdown of route. If the time is exceeded the route termination will be forcible                                                                   |
  | server_port            | INT           | 8080                       | A builtin http-server port for metrics or database changes applying. Zero or a negative value disables the builtin HTTP-server (`/metrics`, `/db/apply`) and stops per-IP statistics collection; in this mode alerts work in a limited way: only route start/stop events are sent. Changing this column on the fly starts or stops the server on the next config apply |
  | auto_apply_minutes     | INT           | 10                         | A database changes auto applying time in minutes. If the time reached the app is going to receive and apply changes automaticly. Ignores for yaml-config                             |

  A **`route`** table has next columns:

  | Column              | Type        | Example value | Description                                                                                              |
  |---------------------|-------------|---------------|----------------------------------------------------------------------------------------------------------|
  | unit_id             | INT         | 1             | The link to an id column of the `unit` table                                                             |
  | name                | VARCHAR(64) | MySiteName    | The name of route                                                                                        |
  | pool_size           | INT         | 20            | Max count of virtual threads which the route can maintain                                                |
  | idle_timeout_seconds | INT        | 300           | Idle timeout in seconds. A connection is dropped when neither direction transfers any data during this period. It protects the route's connection pool from zombie connections. 0 disables the idle reaping: connections live until a real EOF or error occurs and dead peers are reaped by TCP keepalive |
  | tls_cache_size      | INT         | 100           | Count of clients the connections of which can be resumed without repeat of heavy handshake               |
  | tls_cache_timeout   | INT         | 1800          | Timeout in seconds for clients the connections of which can be resumed without repeat of heavy handshake |
  | filter_id           | INT         | 1             | The link to an id column of the `filter` table                                                           |
  | gateway_port        | INT         | 443           | Port number for listening connections                                                                    |
  | gateway_keystore_id | INT         | 1             | The link to an id column of the `keystore` table for incoming TLS connections                            |
  | gateway_tls_enabled | BOOL        | FALSE         | Enables and disables TLS-mode. When false the gateway operates with traffic without any impact           |
  | gateway_tls_mutual  | BOOL        | FALSE         | If true the gateway will require a client certificate                                                    |
  | target_port         | INT         | 80            | Port number for establishing of connections with a target server or machine                              |
  | target_host         | TEXT        | 192.168.0.1   | IP-address or hostname of target server or machine                                                       |
  | target_keystore_id  | INT         | 1             | The link to an id column of the `keystore` table for target TLS connections                              |
  | target_tls_enabled  | BOOL        | TRUE          | Enable or disable TLS-mode with target server or machine                                                 |
  | gateway_tls_alpn        | VARCHAR(255)           | h2          | The ALPN-value of TLS-mode to negotiate with target client                                                    |
  | target_tls_alpn       | VARCHAR(255)               | h2         | The ALPN-value of TLS-mode to negotiate with target server             |

  A **`keystore`** table has next columns:

  | Column          | Type  | Example value                                    | Description                                                                 |
  |-----------------|-------|--------------------------------------------------|-----------------------------------------------------------------------------|
  | description     | TEXT  | My keystore for a connecting with my wifi-router | The description field and doesn't impact to work                            |
  | ca_chain        | TEXT  | PEM-content of CA-chain                          | The Base64-encoded PKSC12-keystore which contains certificate chain and key |
  | tls_certificate | TEXT  | User certificate                                 | The password for the given keystore and for a key inside the keystore       |
  | tls_key         | TEXT  | User key for certificate                         | The password for the given keystore and for a key inside the keystore       |

  A **`filter`** table has next columns:

  | Column       | Type   | Example value                  | Description                                                                                                                                                                                    |
  |--------------|--------|--------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
  | description  | TEXT   | My filter                      | The description field and doesn't impact to work                                                                                                                                               |
  | mode         | TEXT   | blacklist/whitelist            | Mode for filtration. If user is picked up a blacklist connections from enumerated IP-addresses will be dropped. If user select the whitelist all connections will be dropped except enumerated |

  A **`filter_ip_addr`** table has next columns:

  | Column     | Type | Example value | Description                                                        |
  |------------|------|---------------|--------------------------------------------------------------------|
  | ip         | TEXT | 192.168.0.2   | IP-address for applying filtration                                 |
  | filter_id  | INT  | 1             | The link to an id column of the `filter` table for filtration mode |
