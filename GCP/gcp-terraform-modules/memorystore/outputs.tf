output "redis_host" {
  value = google_redis_instance.service.host
}
output "redis_port" {
  value = google_redis_instance.service.port
}
output "redis_uri" {
  value     = "${google_redis_instance.service.host}:${google_redis_instance.service.port},password=${google_redis_instance.service.auth_string},abortConnect=False,syncTimeout=10000"
  sensitive = true
}
