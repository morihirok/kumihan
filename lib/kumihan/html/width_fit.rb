# frozen_string_literal: true

module Kumihan
  module Html
    # Probe complete layouts: scaling a single box would change relative type sizes.
    module WidthFit
      MIN_RATIO = 0.5
      STEPS = 10

      def self.zoom(requested, &)
        return requested if fits?(requested, &)

        low = requested * MIN_RATIO
        raise Error, "HTML exceeds available width even at 50% of requested zoom" unless fits?(low, &)

        refine(low, requested, &)
      end

      def self.refine(low, high, &)
        STEPS.times do
          middle = low + ((high - low) / 2)
          if fits?(middle, &)
            low = middle
          else
            high = middle
          end
        end
        low
      end

      def self.fits?(zoom)
        yield zoom
        true
      rescue WidthOverflow
        false
      end
      private_class_method :fits?, :refine
    end
  end
end
