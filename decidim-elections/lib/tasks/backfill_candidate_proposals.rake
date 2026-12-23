# frozen_string_literal: true

namespace :decidim do
  namespace :elections do
    desc "Backfill native candidate proposal links from Election response options"
    task backfill_candidate_proposals: :environment do
      proposal_class = "Decidim::Proposals::Proposal".safe_constantize
      abort "decidim-proposals is not available" unless proposal_class
      normalize = lambda { |value| I18n.transliterate(value.to_s).downcase.gsub(/[[:space:]]+/, " ").strip }
      translated = lambda do |localized|
        next "" unless localized.respond_to?(:values)

        localized[I18n.locale.to_s].presence ||
          localized.values.find(&:present?).presence ||
          ""
      end
      taxonomy_name_matches = lambda do |taxonomy, label|
        taxonomy.name.values.any? { |value| normalize.call(value) == normalize.call(label) }
      end

      linked = 0
      ambiguous = 0
      unresolved = 0

      Decidim::Elections::Election.find_each do |election|
        organization = election.organization
        position_root = organization.taxonomies.roots.find do |taxonomy|
          taxonomy_name_matches.call(taxonomy, "Poste visé")
        end

        next unless position_root

        election.questions.find_each do |question|
          position_taxonomy = question.taxonomies.find do |taxonomy|
            taxonomy.parent_id == position_root.id
          end

          position_taxonomy ||= position_root.children.find do |taxonomy|
            taxonomy_name_matches.call(taxonomy, translated.call(question.body))
          end

          next unless position_taxonomy

          question.update!(taxonomies: [position_taxonomy]) if question.taxonomies.blank?

          candidate_type = organization.taxonomies.find do |taxonomy|
            taxonomy_name_matches.call(taxonomy, "Candidature")
          end

          next unless candidate_type

          proposals = proposal_class.all.select do |proposal|
            proposal.component&.organization == organization &&
              proposal.published_at.present? &&
              !proposal.withdrawn_at.present? &&
              proposal.taxonomies.map(&:id).include?(candidate_type.id) &&
              proposal.taxonomies.map(&:id).include?(position_taxonomy.id)
          end

          question.response_options.find_each do |option|
            if option.candidate_proposal
              linked += 1
              next
            end

            option_name = normalize.call(translated.call(option.body))
            matches = proposals.select do |proposal|
              title = normalize.call(translated.call(proposal.title))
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
