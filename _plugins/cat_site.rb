# frozen_string_literal: true
# 우아헬스: 상호·인허가일 기준 유형 × 지역 목록 페이지
require_relative 'cat_pages'

module WooaCatSite
  # key => [slug, 표시명, 판별 람다(name, 인허가일)]
  KINDS = {
    'pt' => ['pt', 'PT·퍼스널 트레이닝 헬스장', ->(n, _) { n =~ /PT|피티|퍼스널|personal/i }],
    'pilates' => ['pilates', '필라테스 함께 하는 헬스장', ->(n, _) { n =~ /필라테스|pilates/i }],
    'yoga' => ['yoga', '요가 함께 하는 헬스장', ->(n, _) { n =~ /요가|yoga/i }],
    'crossfit' => ['crossfit', '크로스핏 박스', ->(n, _) { n =~ /크로스핏|crossfit/i }],
    '24h' => ['24h', '24시 헬스장', ->(n, _) { n =~ /24\s*(시|h|짐|휘|핏|\z)|24시/i }],
    'women' => ['women', '여성 전용 헬스장', ->(n, _) { n =~ /여성|우먼|레이디|wom[ae]n|lady/i }],
    'new' => ['new', '새로 문 연 헬스장', ->(_, d) { d >= '2025-01-01' }],
    'long' => ['long-running', '10년 넘게 운영한 헬스장', ->(_, d) { !d.empty? && d <= '2016-12-31' }]
  }.freeze

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      path = File.join(site.source, '_rawdata/gym.json')
      return unless File.exist?(path)

      hub = File.join(site.source, '_rawdata/hub_items.json')
      places = File.exist?(hub) ? JSON.parse(File.read(hub, encoding: 'utf-8')).to_h { |i| [i['slug'], i] } : {}
      rows = JSON.parse(File.read(path, encoding: 'utf-8')).reject { |g| g['slug'].to_s.empty? }
      items = rows.map do |g|
        place = places[g['slug']] || {}
        date = g['permitDate'].to_s
        { name: g['storeName'], url: "/gym/#{g['slug']}/",
          cats: KINDS.filter_map { |key, (_, _, test)| key if test.call(g['storeName'].to_s, date) },
          sido: g['doShort'].to_s, city: g['sigungu'].to_s, dong: place['dong'].to_s, addr: g['addr'],
          phone: place['tel'].to_s, sub: '', extra: date.empty? ? '' : "인허가 #{date}", date: date }
      end

      builder = WooaCat::Builder.new(site, items, conf)
      n = builder.build
      site.pages.each do |page|
        layout = page.data['layout']
        sido = page.data['doShort'] || page.data['sido'] || page.data['do_name']
        next unless sido && %w[region hub_sg hub_dong].include?(layout)

        city = layout == 'region' ? nil : page.data['sigungu']
        dong = layout == 'hub_dong' ? page.data['dong'] : nil
        page.data['catLinks'] = builder.links_for(sido, city, dong)
      end
      Jekyll.logger.info 'CatGenerator:', "헬스장 유형×지역 페이지 #{n}개"
    end

    private

    def conf
      {
        slugs: KINDS.to_h { |c, v| [c, v[0]] },
        labels: KINDS.to_h { |c, v| [c, v[1]] },
        title_tail: '위치·전화번호',
        index_title: '유형별 헬스장 찾기',
        index_lead: 'PT, 필라테스, 24시, 여성 전용, 새로 문 연 곳처럼 원하는 유형을 고르면 동네별 헬스장을 볼 수 있습니다.',
        source: '체력단련장업 인허가 공공데이터의 영업 중인 업소입니다. 유형은 상호와 인허가일로 나눈 것이라 실제 프로그램·운영시간과 다를 수 있으니 방문 전에 확인하세요.',
        stats: method(:stats),
        faq: [
          ['회원권을 끊기 전에 무엇을 확인해야 하나요?', '환불 규정, 중도 해지 위약금, 체육시설 보증보험 가입 여부를 계약서에서 확인하세요.'],
          ['가격은 얼마인가요?', '이 데이터에는 이용료가 없습니다. 업소에 직접 문의하거나 현장에 게시된 가격표를 확인하세요.']
        ]
      }
    end

    def stats(list, _kind)
      lines = []
      dated = list.reject { |i| i[:date].empty? }
      unless dated.empty?
        newest = dated.max_by { |i| i[:date] }
        oldest = dated.min_by { |i| i[:date] }
        lines << "가장 최근에 인허가된 곳: #{newest[:name]} (#{newest[:date]})"
        lines << "가장 오래된 곳: #{oldest[:name]} (#{oldest[:date]})" if dated.size > 1
        recent = dated.count { |i| i[:date] >= '2025-01-01' }
        lines << "2025년 이후 인허가: #{WooaHub.comma(recent)}곳" if recent.positive?
      end
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end
  end
end
