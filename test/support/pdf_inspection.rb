# frozen_string_literal: true

module PdfInspection
  def referenced_stream(pdf, key)
    object_number = pdf.match(%r{/#{key} (\d+) 0 R})[1]
    stream = pdf.match(%r{\n#{object_number} 0 obj\n<< /Length (\d+)[^\n]*\nstream\n})
    pdf.byteslice(stream.end(0), stream[1].to_i)
  end

  def assert_pdf_document(pdf)
    assert pdf.start_with?("%PDF-")
    assert_includes pdf, "xref"
    assert_includes pdf, "trailer"
  end

  def assert_pdf_file_includes(path, text)
    pdf = File.binread(path)

    assert_pdf_document(pdf)
    assert_includes pdf, text
  end

  def assert_pdf_includes_all(pdf, texts)
    texts.each { |text| assert_includes pdf, text }
  end

  def pdf_streams(pdf)
    pdf.scan(/stream\n(.*?)\nendstream/m).flatten
  end

  def pdf_page_count(pdf)
    pdf.match(%r{/Type /Pages /Kids \[[^\]]*\] /Count (\d+)})[1].to_i
  end

  # Follows Kumihan's flat page tree and single content stream per page.
  def pdf_page_contents(pdf)
    offsets, root = pdf_xref(pdf)
    catalog = pdf_dictionary(pdf, offsets.fetch(root))
    pages_id = catalog[%r{/Pages (\d+) 0 R}, 1].to_i
    pages = pdf_dictionary(pdf, offsets.fetch(pages_id))
    kids = pages[%r{/Kids \[([^\]]*)\]}, 1].scan(/(\d+) 0 R/).flatten
    kids.map { |page_id| pdf_page_content(pdf, offsets, page_id.to_i) }
  end

  def assert_pdf_stream_includes(pdf, index, text)
    stream = pdf_streams(pdf).fetch(index)

    assert_includes stream, text
  end

  private

  def pdf_xref(pdf)
    xref_position = pdf[/\nstartxref\n(\d+)\n%%EOF\n\z/, 1].to_i
    xref = pdf.byteslice(xref_position..)
    count = xref[/\Axref\n0 (\d+)\n/, 1].to_i
    offsets = xref.lines.drop(2).first(count).map { |entry| entry.split.first.to_i }
    root = xref[%r{\ntrailer\n<< /Size \d+ /Root (\d+) 0 R}, 1].to_i
    [offsets, root]
  end

  def pdf_dictionary(pdf, offset)
    pdf.match(/\G\d+ 0 obj\n(<<[^\n]*>>)\n/, offset)[1]
  end

  def pdf_page_content(pdf, offsets, page_id)
    page = pdf_dictionary(pdf, offsets.fetch(page_id))
    content_id = page[%r{/Contents (\d+) 0 R}, 1].to_i
    stream = pdf.match(%r{\G\d+ 0 obj\n<< /Length (\d+) >>\nstream\n}, offsets.fetch(content_id))
    pdf.byteslice(stream.end(0), stream[1].to_i)
  end
end
