# frozen_string_literal: true

PgSearch.unaccent_function = "folio_unaccent"

PgSearch.multisearch_options = {
  using: { tsearch: { prefix: true } },
  ignoring: :accents,
}

# pg_search removes apostrophes and backslashes from the query before folio_unaccent runs on it,
# but folio_unaccent turns these characters into them again (e.g. the prime in "12′" into "'"),
# which breaks the tsquery with PG::SyntaxError. Remove them from the query as well.
module Folio::PgSearchTsqueryTerm
  UNACCENTED_TO_TSQUERY_SYNTAX = /[ŉʹʻʼʽˈ‛′＇＼]/

  private
    def tsquery_for_term(unsanitized_term)
      super(unsanitized_term.gsub(UNACCENTED_TO_TSQUERY_SYNTAX, " "))
    end
end

PgSearch::Features::TSearch.prepend(Folio::PgSearchTsqueryTerm)
