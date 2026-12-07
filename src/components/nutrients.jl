module Nutrients

using EcologicalNetworksDynamics.Interface: IT

# The compartment defining nutrients nodes, akin to `Species`.
# This defines a new (complete) web linking producers to nutrients.
include("nutrients/nodes.jl") # "Nodes" because "Nutrients" is already the module name.

# Node fields.
include("nutrients/turnover.jl")
include("nutrients/supply.jl")

# Edge fields.
include("nutrients/concentration.jl")
include("nutrients/half_saturation.jl")

end
