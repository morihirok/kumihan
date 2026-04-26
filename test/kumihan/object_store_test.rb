# frozen_string_literal: true

require "test_helper"

class KumihanObjectStoreTest < Minitest::Test
  def test_adds_numbered_objects_and_references
    store = Kumihan::ObjectStore.new
    first = store.add("<< /Type /Catalog >>")
    second = store.add("<< /Type /Pages >>")

    assert_equal "1 0 R", first.reference
    assert_equal "2 0 R", second.reference
  end

  def test_allows_body_to_be_filled_after_reference_is_reserved
    store = Kumihan::ObjectStore.new
    catalog = store.add
    pages = store.add("<< /Type /Pages >>")
    catalog.body = "<< /Type /Catalog /Pages #{pages.reference} >>"

    pdf = store.to_pdf(root: catalog)

    assert_includes pdf, "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj"
  end

  def test_serializes_xref_and_trailer_with_root_reference
    store = Kumihan::ObjectStore.new
    root = store.add("<< /Type /Catalog >>")

    pdf = store.to_pdf(root:)

    assert pdf.start_with?("%PDF-")
    assert_includes pdf, "xref\n0 2\n"
    assert_includes pdf, "trailer\n<< /Size 2 /Root 1 0 R >>"
    assert_includes pdf, "startxref"
    assert pdf.end_with?("%%EOF\n")
  end
end
