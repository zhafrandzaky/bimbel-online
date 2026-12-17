# LOGBOOK Kelompok 8: Bimbel Cerdas Mandiri

| Tanggal | Anggota | Yang dikerjakan | Kendala dan solusi | Commit |
|---|---|---|---|---|
| 17-12-2026 | Muh. Zhafran Dzaky (Anggota 1) | Menyiapkan 2 VM (manager 192.168.122.100, worker 192.168.122.101), membentuk Swarm 2 node dengan label `role=data` dan `role=app`, membuat overlay network `bimbel-net` | SSH ke GitHub port 22 diputus jaringan, diatasi dengan `ssh.github.com` port 443. RAM laptop terbatas, VM manager diturunkan ke 5 GB dan container lama dihentikan | c2ddfc0 |
| 17-12-2026 | Muh. Zhafran Dzaky (Anggota 1) | Mengatur ufw di kedua node: hanya 22, 4001, dan port Swarm (2377, 7946, 4789) dari node pasangan. Verifikasi dengan nmap dari laptop | Port yang dipublikasikan Docker melewati ufw, diatasi dengan menghentikan container yang tidak diperlukan (Portainer) dan memverifikasi dengan nmap | 6f50e21 |
