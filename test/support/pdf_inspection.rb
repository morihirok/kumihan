# frozen_string_literal: true

module PdfInspection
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

  def assert_pdf_stream_includes(pdf, index, text)
    stream = pdf_streams(pdf).fetch(index)

    assert_includes stream, text
  end
end
