let
  nixosKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJTj2/WRs75eDyLPcJzJW5LlZHeS76pbC1HGavRB79bn";
  darwinKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE1TzsK/VfkieVdyccxlpvyiYLHAM85ZY5yQBosmS5SJ";

  infrastructureRecipients = [
    nixosKey
    darwinKey
  ];
in
{
  "hetzner.age".publicKeys = infrastructureRecipients;
  "browser-limits.age".publicKeys = infrastructureRecipients;
}
