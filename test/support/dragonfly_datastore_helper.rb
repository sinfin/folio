# frozen_string_literal: true

module DragonflyDatastoreHelper
  private
    # Returns the options passed to the Dragonfly datastore `write` while
    # running the block. Files are still written.
    def capture_datastore_write_options(&block)
      datastore = Dragonfly.app.datastore
      write = datastore.method(:write)
      write_options = []

      datastore.stub(:write, ->(content, opts = {}) { write_options << opts; write.call(content, opts) }, &block)

      write_options
    end
end
