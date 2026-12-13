module MultiplexInterface

using EcologicalNetworksDynamics.NontrophicInteractions: Mx

using EcologicalNetworksDynamics.Tests: @u2dfails
using Test

# Shorten argument parser names.
nocontext(; kwargs...) = Mx.parse_multiplex_arguments(kwargs)
with_parm(p; kwargs...) = Mx.parse_interaction_for_multiplex_parameter(p, kwargs)
with_int(i; kwargs...) = Mx.parse_multiplex_parameter_for_interaction(i, kwargs)

@testset "Multiplex API" begin

    # Test semantic guards: constraints regarding the arguments *meaning*.

    # The same check is performed regardless of the input type,
    # although the message does reflect the input type.
    @u2dfails(
        nocontext(trophic = (sym = true,)),
        "No need to specify symmetry parameter for the trophic layer (sym within trophic) \
         since the adjacency matrix is already specified in the foodweb.",
    )
    @u2dfails(
        nocontext(sym = (trophic = true,)),
        "No need to specify symmetry parameter for the trophic layer (trophic within sym) \
         since the adjacency matrix is already specified in the foodweb.",
    )
    @u2dfails(
        nocontext(sym_t = true),
        "No need to specify symmetry parameter for the trophic layer (sym_t) \
         since the adjacency matrix is already specified in the foodweb.",
    )
    @u2dfails(
        with_int(:trophic; sym = true),
        "No need to specify symmetry parameter for the trophic layer (sym) \
         since the adjacency matrix is already specified in the foodweb.",
    )
    @u2dfails(
        with_parm(:sym; trophic = true),
        "No need to specify symmetry parameter for the trophic layer (trophic) \
         since the adjacency matrix is already specified in the foodweb.",
    )

    # Overspecified adjacency matrix.
    @u2dfails(
        with_int(:refuge; L = 5, C = 8),
        "Ambiguous specifications for refuge matrix adjacency: \
         both connectance (C) and number_of_links (L) \
         have been specified. Consider removing one.",
    )
    @u2dfails(
        nocontext(; A_refuge = [0 0;], L = (r = 5,)),
        "Ambiguous specifications for refuge matrix adjacency: \
         both topology (A_refuge) and number_of_links (r within L) \
         have been specified. Consider removing one.",
    )

    @u2dfails(
        nocontext(; sym = (refuge = true,), A_r = [0 0;]),
        "Symmetry has been specified for refuge matrix adjacency (refuge within sym) \
         but the matrix has also been explicitly given (A_r). \
         Consider removing symmetry specification.",
    )
    @u2dfails(
        with_int(:r; sym = true, A = [0 0;]),
        "Symmetry has been specified for refuge matrix adjacency (sym) \
         but the matrix has also been explicitly given (A). \
         Consider removing symmetry specification.",
    )

    # Underspecified adjacency matrix.
    @u2dfails(
        nocontext(; sym = (refuge = true,)),
        "Symmetry has been specified for refuge matrix adjacency (refuge within sym) \
         but it is unspecified how the matrix is supposed to be generated. \
         Consider specifying connectance (eg. with C_refuge) \
         or the number of desired links (eg. with L_refuge).",
    )
    @u2dfails(
        with_int(:r; sym = true),
        "Symmetry has been specified for refuge matrix adjacency (sym) \
         but it is unspecified how the matrix is supposed to be generated. \
         Consider specifying connectance (eg. with connectance) \
         or the number of desired links (eg. with n_links).",
    )

end

end
