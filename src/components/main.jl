# Consume `NetworkFramework` to specify the components handed out to end users.

# Mostly, separate "data" components (typically, biorates)
# from "functional" components (typically functional responses):
# data components bring data to the model (≈ fields in `Network`),
# while functional components specify the behaviour of the model (≈ code in `Codegen`)
# based on the data they depend on.
# TODO: reify these two sorts of components in `Interface`?
#       In the end: data requires behaviour and other data to be *built*,
#       so it's a blueprint expansion requirement,
#       but behaviour requires data to be *ran*, so it's a true component requirement?

# To best understand subsequent code, read following files in order.

# First example graph-level data.
include("./temperature.jl")

# First example of a nodes class.
include("./species.jl")

# First example of nodes data. ####
include("./trophic_type.jl")      # (although these two are rather special)
#
# First example of an edges web. ##
include("./foodweb.jl")

if false # DEBUG (alleviate compile time)
    # First example of *numeric* nodes data.
    include("./body_mass.jl")

    # First example of nodes data, that require checking against model values.
    include("./metabolic_class.jl")

    # Nodes data only relevant to a sub-class.
    # Possibly constructed from allometric blueprints.
    include("./growth.jl")

    # First example of edges data.
    include("./efficiency.jl")

    # ==========================================================================================
    # Grow the components library, not illustrating anymore.

    # Graph-level data.
    include("./hill_exponent.jl")

    # Node-level data.
    include("./mortality.jl")
    include("./metabolism.jl")

    # Subnode-level data.
    include("./carrying_capacity.jl")
    include("./maximum_consumption.jl")
    include("./half_saturation_density.jl")
    include("./intraspecific_interference.jl")
    include("./consumption_rate.jl")

    # Edge-level data.
    include("./producer_competition.jl")
    include("./consumer_preference.jl")
    include("./handling_time.jl") # First example allometry on *edges* field.
    include("./attack_rate.jl")

    # Introduce nutrients: a second class of nodes, and corresponding fields.
    include("./nutrients.jl")
    export Nutrients
end

include("./nontrophic_interactions.jl")
using .NontrophicInteractions

# XXX: On hold beyond this line, reintroduce as needed after internals refactoring.
# ==========================================================================================
# Helpers.

# Behaviour blueprints typically "optionally bring" other blueprints.
# This utils factorizes how args/kwargs are passed from its inner constructor
# to each of its fields.
#  include("./args_to_fields.jl")

#  # Replicated/adapted from the above.
#  # TODO: factorize subsequent repetitions there.
#  # Easier once the Internals become more consistent?

#  # Namespace nutrients data.

#  # The above components mostly setup *data* within the model.
#  # In the next they mostly specify the *code* needed to simulate it.
#  include("./producer_growth.jl")
#  include("./functional_responses.jl")
#  # Metabolism and Mortality are also technically code components,
#  # but they are not reified yet and only reduce
#  # to the single data component they each bring.
