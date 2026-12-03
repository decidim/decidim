# frozen_string_literal: true

require "csv"

module Decidim
  module Exporters
    # CSV exporter with the same output as Decidim::Exporters::CSV, but with memory
    # usage independent of the collection size.
    #
    # Decidim::Exporters::CSV serializes the whole collection into an array of hashes
    # and builds the CSV as a single String, so exporting a big collection (e.g. all
    # the users of an organization) needs several GB of RAM.
    #
    # This exporter works in two passes:
    #
    # 1. `add` loads the records in batches, serializes and flattens each of them and
    #    spools the resulting row to a temporary file, collecting the union of the
    #    headers (rows of the same collection may have different keys, e.g. one
    #    column per locale).
    # 2. `write_to` writes the headers and then each spooled row to any IO object
    #    (a file, a zip entry...), one line at a time.
    #
    # Rows are spooled with Marshal so values reach the CSV writer with the same
    # Ruby types as in Decidim::Exporters::CSV, producing exactly the same output.
    class StreamingCSV < CSV
      BATCH_SIZE = 500

      attr_reader :count, :headers_without_locales

      def initialize(serializer, col_sep: Decidim.default_csv_col_sep)
        super([], serializer)
        @col_sep = col_sep
        @headers = {}
        @headers_without_locales = []
        @count = 0
        @spool = Tempfile.new(["open-data", ".spool"], binmode: true)
      end

      # Public: Serializes and spools every record of the collection. It can be
      # called several times to export many collections into the same CSV.
      #
      # collection - An ActiveRecord::Relation (loaded in batches) or an Array.
      #
      # If loading or serializing a record fails, the spool file is removed before
      # raising the error, as `write_to` will not be called.
      def add(collection)
        each_record(collection) do |resource|
          serialized = @serializer.new(resource).run
          @headers_without_locales = serialized.keys if @count.zero?

          row = flatten(serialized).transform_values { |value| custom_sanitize(value) }
          row.each_key { |header| @headers[header] = true }
          Marshal.dump(row, @spool)
          @count += 1
        end

        self
      rescue StandardError
        @spool.close!
        raise
      end

      # Public: Writes the CSV to the given IO and removes the spool file.
      #
      # Returns nothing.
      def write_to(io)
        headers = self.headers
        io << ::CSV.generate_line(headers, col_sep: @col_sep)

        @spool.flush
        @spool.rewind
        until @spool.eof?
          # qlty-ignore: brakeman:BRAKE0025
          row = Marshal.load(@spool) # rubocop:disable Security/MarshalLoad -- only reads the rows spooled above
          io << ::CSV.generate_line(headers.map { |header| row[header] }, col_sep: @col_sep)
        end
      ensure
        @spool.close!
      end

      def headers
        @headers.keys
      end

      def export(*)
        raise NotImplementedError, "use #add and #write_to"
      end

      private

      def each_record(collection, &)
        if collection.respond_to?(:find_each)
          collection.find_each(batch_size: BATCH_SIZE, &)
        else
          collection.each(&)
        end
      end
    end
  end
end
