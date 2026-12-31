# 街合わせ

2つの場所の中間地点を地図に表示します。

住所検索は [LocationIQ](https://locationiq.com/) または [Nominatim](https://nominatim.org/) (どちらも OpenStreetMap のデータ)、地図は[地理院タイル](https://maps.gsi.go.jp/development/ichiran.html)を使っています。

環境変数 `LOCATIONIQ_API_KEY` に LocationIQ のAPIキーを設定すると LocationIQ を優先し、回数の上限や障害で使えないときだけ Nominatim を使います。キーがなければ Nominatim だけを使います。手元で動かすだけならキーは不要です。

### Install:
Ruby 3.3 以上 (3.x) が必要です。

    % bundle install

### Run:
    % bundle exec foreman start

http://localhost:5000 を開きます。

### Test:
    % bundle exec ruby test/app_test.rb

### API:
    /rendezvous.json?渋谷駅,東京駅
    /rendezvous.msgpack?渋谷駅,東京駅

### Deploy to Render:
`render.yaml` に設定があります。[Render](https://dashboard.render.com/blueprints) で New Blueprint Instance を選び、このリポジトリをつなぐと公開されます。`LOCATIONIQ_API_KEY` には LocationIQ のAPIキーを入力します。

無料プランでは、15分アクセスがないと停止し、次の表示に1分ほどかかります。
