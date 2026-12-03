# Prototipe Hutan 3D Low-Poly: Generator Pohon Bertahap & Indikator Radius Tanam (Godot Engine 4)

Prototipe game 3D first-person di **Godot Engine 4** (GDScript) dengan **generator pohon prosedural alami (batang membengkok, cabang batang/forked trunk, ranting meliuk lebat)**, batas ketinggian acak yang dapat diatur, **sistem indikator radius tanam dinamis (Hijau & Merah)**, siklus pertumbuhan bertahap (*Multi-Stage Growth*), dan suasana hutan sore hari (*Golden Hour*) berkabut realistis.

---

## 🌳 Fitur Baru: Generator Pohon Organik & Variatif

1. **Rentang Ketinggian Fleksibel (Min & Max)**:
   - Setiap tahap pertumbuhan memiliki parameter batas ketinggian minimum dan maksimum yang dapat diatur lewat Godot Inspector di `ProceduralTree.gd`:
     - **Pohon Muda (Sapling)**: `1.6m` s/d `2.6m` (`sapling_height_min` & `sapling_height_max`).
     - **Pohon Sedang (Medium Tree)**: `4.2m` s/d `6.8m` (`medium_height_min` & `medium_height_max`).
     - **Pohon Besar (Mature Tree)**: `8.5m` s/d `14.0m` (`mature_height_min` & `mature_height_max`).
   - Ukuran ketebalan batang dan sebaran kanopi menyesuaikan secara proporsional sesuai tinggi yang di-generate.

2. **Batang Membengkok & Melengkung Alami (Crooked Trunk)**:
   - Batang tidak lagi berupa silinder kaku atau sekadar busur sederhana, melainkan memiliki kelokan multi-arah (*S-curve*) dan lengkungan organik yang bervariasi di setiap pohon.
   - Dilengkapi *root flaring* di pangkal batang agar menancap kokoh di tanah.

3. **Cabang Batang Pokok (Forked Trunk / Co-dominant Stems)**:
   - Batang pohon dapat **bercabang menjadi batang pokok kedua (bukan sekadar ranting biasa)** pada ketinggian 35%–58% pohon.
   - Cabang batang ini memiliki ketebalan masif (68%–82% dari diameter batang utama) dan menjulang ke atas seperti batang kembar.
   - Cabang batang ini juga menumbuhkan dahan-dahan meliuk dan klaster kanopi daunnya sendiri.

4. **Dahan & Ranting Jauh Lebih Meliuk dan Bercabang**:
   - Ranting menggunakan kurva *multi-segment spine* dengan liukan ke samping (*meander S-curve*) dan respon fototropisme alami (sedikit melorot karena beban kayu lalu ujungnya melengkung naik ke atas mengejar sinar matahari).
   - Memiliki percabangan hierarkis: dahan primer -> dahan sekunder -> mini-twig di ujung ranting.

5. **Pohon Muda & Sedang yang Lebih Bervariasi**:
   - **Pohon Muda (Sapling)**: Batang ramping dengan liukan lentur, 3–5 ranting meliuk dengan daun di ujungnya.
   - **Pohon Sedang (Medium)**: Batang membengkok dengan 70% peluang memiliki cabang batang muda, 4–6 dahan meliuk dengan sub-ranting dan kanopi lebat.

---

## 🎯 Indikator Radius Tanam Dinamis (Bulatan Hijau & Merah)

Saat player mengarahkan crosshair ke tanah/ground untuk menanam, akan muncul **bulatan radius proyeksi holografis di permukaan tanah**:

1. **Hanya Muncul Saat Player Membidik Tanah**:
   - Bulatan radius **hanya tampil saat player mengarahkan crosshair ke tanah dalam jangkauan tanam** untuk menanam benih.
   - Bulatan ini **tidak menempel permanen pada setiap pohon atau benih di dunia**, sehingga pemandangan hutan tetap bersih, asri, dan imersif.
   - Begitu crosshair diarahkan ke langit, pohon, atau di luar jangkauan, bulatan otomatis menghilang.

2. **Dinamika Warna (Hijau vs Merah)**:
   - 🟢 **Bulatan HIJAU (`Valid`)**: Titik tanah tersebut aman dan bebas dari tanaman lain. Player dapat menekan **Klik Kiri** atau tombol **E** untuk menanam benih baru.
   - 🔴 **Bulatan MERAH (`Invalid`)**: Titik tanah tersebut **terlalu dekat dengan tanaman lain** (baik benih yang sedang tumbuh maupun pohon muda, sedang, atau besar). Player tidak bisa menanam di titik itu dan harus mencari titik lain yang berjarak aman.

3. **Ukuran Radius Pas & Nyaman (Radius 3.5 Meter / Jarak Aman 7.0 Meter Antar Pohon)**:
   - Disesuaikan agar pas dengan bentang kanopi pohon rimbun tanpa terlalu lebar.
   - Memberikan kebebasan bagi player untuk menanam hutan yang rimbun namun tetap mencegah pohon saling menabrak batang satu sama lain.

---

## 🌲 Siklus Pertumbuhan Bertahap (Multi-Stage Tree Growth)

1. **Tahap 1: Benih Tertanam (Seed) — 3 Detik**
   - Gundukan tanah dan benih berdenyut (*breathing pulse*). Teks 3D: `🌱 Benih: 3.0s`.
2. **Tahap 2: Pohon Muda (Sapling) — 5 Detik**
   - Tinggi variatif **1.6–2.6m**, batang ramping berliuk, 3–5 ranting kecil meliuk dengan daun di ujungnya. Teks 3D melayang adaptif: `🌿 Pohon Muda: 5.0s`.
3. **Tahap 3: Pohon Sedang (Medium Tree) — 10 Detik**
   - Tinggi variatif **4.2–6.8m**, batang membengkok seukuran ranting besar dengan potensi cabang batang, dahan & sub-ranting meliuk lebat. Teks 3D melayang adaptif: `🌳 Pohon Sedang: 10.0s`.
4. **Tahap 4: Pohon Besar Rimbun (Mature Full Tree) — Permanen**
   - Tinggi megah bervariasi **8.5–14.0m**, batang membengkok dengan cabang batang pokok (*forked trunk*), kanopi super lebat menutupi dahan atas, shader angin dinamis (*Wind Sway*), dan partikel daun gugur santai melayang lambat. Teks 3D hilang otomatis.

---

## 🌅 Pencahayaan Sore Hari (Golden Hour) & Kabut Realistis
- **Matahari Senja Rendah**: Kemiringan matahari rendah (`-16°`) dengan pendaran emas hangat (`Color(1.0, 0.78, 0.52)`), menghasilkan bayangan panjang pohon yang dramatis.
- **Kabut Atmosferik Realistis**: Menggunakan *sun scatter* dan *volumetric fog* yang menangkap pendaran cahaya matahari sore menembus celah dedaunan (*sunlit god rays*).

---

## 🎮 Kontrol Game
- **W, A, S, D**: Bergerak (Maju, Kiri, Mundur, Kanan).
- **Mouse**: Mengarahkan pandangan sekeliling.
- **Esc**: Mengunci atau melepas kursor mouse.
- **Arahkan ke Tanah**: Muncul bulatan radius (Hijau = Aman, Merah = Terlalu Dekat).
- **Klik Kiri** atau tombol **E**: Menanam benih saat bulatan berwarna hijau.

---

## 📁 Struktur Direktori
```text
tree-generate-prototipe/
├── assets/
│   ├── FBX/                     # Referensi CommonTree
│   ├── OBJ/                     # Referensi CommonTree
│   ├── glTF/                    # Referensi CommonTree
│   └── Textures/                # Bark_NormalTree & Leaves_NormalTree_C (+ Normal map)
├── scenes/
│   ├── Main.tscn                # Scene sore hari (Golden hour, kabut realistis, pameran pohon)
│   ├── Player.tscn              # Player FPS + Bulatan Radius Tanam + HUD
│   ├── PlantedSeed.tscn         # Tahap 1: Benih tertanam (3s)
│   └── ProceduralTree.tscn      # Node pohon bertahap (Sapling 5s -> Medium 10s -> Mature)
├── scripts/
│   ├── Main.gd                  # Inisialisasi dunia & pameran pohon contoh
│   ├── Player.gd                # Kontrol First-Person, raycast, indikator radius & tanam
│   ├── PlantedSeed.gd           # Timer 3s & spawn pohon muda
│   └── ProceduralTree.gd        # Generator pohon prosedural dengan cabang batang & dahan meliuk
├── shaders/
│   ├── leaves_wind.gdshader     # Shader GPU goyangan angin pada dedaunan
│   └── planting_ring.gdshader   # Shader prosedural bulatan radius hijau/merah
└── README.md
```

---

## 🚀 Cara Menjalankan
Buka proyek di **Godot Engine 4** lalu tekan **F5** (atau klik **Play** di kanan atas). Anda akan langsung melihat berbagai pohon contoh dengan berbagai tingkat ketinggian, batang membengkok, dan cabang batang. Arahkan kursor ke tanah untuk menanam pohon baru!
