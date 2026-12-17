module NontrophicInteractions

using EcologicalNetworksDynamics.Display: col, cyan, yellow, green, reset, nsa
using EcologicalNetworksDynamics.Interface:
    I, EN, ST, CS, SL, IT, Component, Network, Model, Blueprint, checkerr, SparseMatrix,
    to_mref, argerr, urefguard
using SparseArrays
using StatsBase
const Nti = NontrophicInteractions

include("./nontrophic_interactions/multiplex_interface.jl")
using .MultiplexInterface: MultiplexParametersDict, InteractionDict
const Mx = MultiplexInterface

"""
Abstract type for components bringing a non-trophic interface layer.
Useful to forbid certain components combinations,
because some functional forms are simply not defined to work with such layers
and *vice versa*.
"""
abstract type Layer <: Component end

# Some non-trophic layer parameters allow default values,
# the others need to be explicitly specified.
# (use named methods instead of lambdas to get better display)
default_competition_functional_form(x, dx) = x < 0 ? x : max(0, x * (1 - dx))
default_facilitation_functional_form(x, dx) = x * (1 + dx)
default_refuge_functional_form(x, dx) = x / (1 + dx)

multiplex_defaults = MultiplexParametersDict(;
    intensity = InteractionDict(;
        competition = 1.0,
        facilitation = 1.0,
        interference = 1.0,
        refuge = 1.0,
    ),
    functional_form = InteractionDict(;
        competition = default_competition_functional_form,
        facilitation = default_facilitation_functional_form,
        refuge = default_refuge_functional_form,
        # (interference has no functional form)
    ),
    symmetry = InteractionDict(;
        competition = true,
        interference = true,
        # Facilitation and Refuge must be non-symmetric.
    ),
)

# There are much things in common accross all current non-trophic layers,
# factorized under the following codegen utils and generic functions.
# But keep in mind that all (future) layers ultimately have their own logic
# that may depart from the typical behaviour defined there.
# It is okay that some layers behave differently and use their own code instead.
include("./nontrophic_interactions/utils.jl")
#  include("./nontrophic_interactions/utils-old.jl") # XXX: ONHOLD while refactoring.

# For each of them,
# one 'Topology' component is defined to specify the associated links between species.
#
# There are typically two blueprints for each topology component:
#   - Specify the raw links.
#   - Draw them at random from a desired number of links XOR connectance
#     and a symmetry requirement.
#     This is a case of *random expansion*, so (model + nti != model + nti) is possible :\
#
# Then, other dependent components specify further data associated with these links:
#   - 'Intensity' (currently limited to uniform intensity by the Internals).
#   - 'FunctionalForm' ('code' component).
# In the future, I expect that more associated data
# can flesh the above, and maybe that they will differ depending on the layer.
#
# Eventually, one 'Layer' component, considered as bringing 'code'
# glues all the above together into one functional unit,
# and constructs the underlying internal 'Layer'.
# HERE: read carefully then refactor to simplify using the new framework.

#  # The following layers code is heavily duplicated,
#  # but keep it as-is since they may diverge in the future.
#  include("./nontrophic_interactions/competition.jl")
#  include("./nontrophic_interactions/facilitation.jl")
#  include("./nontrophic_interactions/interference.jl")
#  include("./nontrophic_interactions/refuge.jl")

export Nti
export interactions_names, multiplex_parameters_names

end
