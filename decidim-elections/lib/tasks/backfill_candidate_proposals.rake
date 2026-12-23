# frozen_string_literal: true

namespace :decidim do
  namespace :elections do
    desc "Backfill native candidate proposal links from Election response options"
    task backfill_candidate_proposals: :environment do
      proposal_class = "Decidim::Proposals::Proposal".safe_constantize
      abort "decidim-proposals is not available" unless proposal_class

      normalize = lambda do |value|
        I18n.transliterate(value.to_s).downcase.gsub(/[[:space:]]+/, " ").strip
      end

      linked = 0
      ambiguous = 0
      unresolved = 0

      Decidim::Elections::Election.find_each do |election|
        organization = election.organization
        position_root = organization.taxonomies.roots.find do |taxonomy|
          normalize.call(taxonomy.name[I18n.locale.to_s]).presence ==
            "poste vise"
        end

        next unless position_root

        election.questions.find_each do |question|
          position_taxonomy = question.taxonomies.find do |taxonomy|
            taxonomy.parent_id == position_root.id
          end

          position_taxonomy ||= position_root.children.find do |taxonomy|
            normalize.call(translated_attribute_for_task(taxonomy.name)) ==
              normalize.call(translated_attribute_for_task(question.body))
          end

          next unless position_taxonomy

          question.taxonomies = [position_taxonomy] if question.taxonomies.blank?

          candidate_type = organization.taxonomies.find do |taxonomy|
            normalize.call(taxonomy.name[I18n.locale.to_s]).presence ==
              "candidature"
          end

          next unless candidate_type

          proposals = proposal_class.all.select do |proposal|
            proposal.component&.organization == organization &&
              proposal.taxonomies.map(&:id).include?(candidate_type.id) &&
              proposal.taxonomies.map(&:id).include?(position_taxonomy.id)
          end

          question.response_options.find_each do |option|
            if option.candidate_proposal
              linked += 1
              next
            end

            option_name = normalize.call(option.body[I18n.locale.to_s])
            matches = proposals.select do |proposal|
              title = normalize.call(proposal.title[I18n.locale.to_s])
              title == option_name || title.start_with?("#{option_name} ")
            end

            if matches.one?
              option.link_resources([matches.first], Decidim::Elections::ResponseOption::CANDIDATE_PROPOSAL_LINK)
              linked += 1
            elsif matches.many?
              ambiguous += 1
              warn "Ambiguous candidate: election=#{election.id} question=#{question.id} option=#{option.id} name=#{option_name}"
            else
              unresolved += 1
              warn "Unresolved candidate: election=#{election.id} question=#{question.id} option=#{option.id} name=#{option_name}"
            end
          end
        end
      end

      puts "Linked=#{linked} Ambiguous=#{ambiguous} Unresolved=#{unresolved}"
    end
  end
end

def translated_attribute_for_task(value)
  value[I18n.locale.to_s].presence ||
    value.values.find(&:present?)
end
