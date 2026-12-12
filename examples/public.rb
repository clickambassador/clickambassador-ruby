# frozen_string_literal: true

# The public marketplace, no token needed:  ruby -Ilib examples/public.rb
require "clickambassador"

client = Clickambassador::Client.new(api_key: nil)

puts "Creator categories:"
client.public.categories.list.first(5).each { |category| puts "  #{category.slug}: #{category.label}" }

puts "Creator levels: #{client.public.levels.list.levels.map(&:label).join(', ')}"

puts "Open campaigns:"
campaigns = client.public.campaigns.list
campaigns.auto_paging_each.first(5).each { |campaign| puts "  #{campaign.name} (#{campaign.type}) by #{campaign.org_name}" }
puts "  none listed right now" if campaigns.data.empty?
