{
  # Unfiltered upstream: adult-content filtering is done explicitly by the
  # generated dnsmasq rules, not by an opaque category resolver (1.1.1.3).
  upstream = "1.1.1.1";
  # Local dnsmasq listens here so every app uses the same rules.
  local = "127.0.0.1";
}
