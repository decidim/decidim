# frozen_string_literal: true

module Decidim
  module Proposals
    autoload :ProposalInputFilter, "decidim/api/proposal_input_filter"
    autoload :ProposalInputSort, "decidim/api/proposal_input_sort"
    autoload :ProposalType, "decidim/api/proposal_type"
    autoload :ProposalsType, "decidim/api/proposals_type"
    autoload :ProposalStatusType, "decidim/api/proposal_status_type"
    autoload :ProposalsMutationType, "decidim/api/mutations/proposals_mutation_type"
    autoload :ProposalMutationType, "decidim/api/mutations/proposal_mutation_type"
    autoload :ProposalAnswerType, "decidim/api/mutations/proposal_answer_type"
    autoload :AnswerProposalAttributes, "decidim/api/mutations/answer_proposal_attributes"
    autoload :CreateProposalType, "decidim/api/mutations/create_proposal_type"
    autoload :ProposalAttributes, "decidim/api/mutations/proposal_attributes"
    autoload :ProposalAttachmentAttributes, "decidim/api/mutations/proposal_attachment_attributes"
    autoload :VoteProposalType, "decidim/api/mutations/vote_proposal_type"
    autoload :UnvoteProposalType, "decidim/api/mutations/unvote_proposal_type"
    autoload :WithdrawProposalType, "decidim/api/mutations/withdraw_proposal_type"
    autoload :UpdateProposalType, "decidim/api/mutations/update_proposal_type"
  end
end
