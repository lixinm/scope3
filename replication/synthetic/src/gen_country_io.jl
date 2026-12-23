using DataFrames
using JLD2
using SparseArrays

function country_io_object(world, country::String)
    n_sector = nrow(world.sectors)
    sector_codes = String.(world.sectors.SECTOR_CODE)
    sic_codes = String.(world.sectors.SIC_CODE)

    identity_concordance = sparse(
        collect(1:n_sector),
        collect(1:n_sector),
        ones(Int, n_sector),
        n_sector,
        n_sector,
    )
    num_i = DataFrame(
        ROW_NUMBER = collect(1:n_sector),
        SECTOR_CODE = sector_codes,
    )
    num_j = DataFrame(
        COL_NUMBER = collect(1:n_sector),
        SECTOR_CODE = sector_codes,
    )
    desc_i = DataFrame(
        SECTOR_CODE = sector_codes,
        SECTOR_CODE_DESC = String.(world.sectors.SECTOR_CODE_DESC),
    )
    desc_j = copy(desc_i)
    sic_columns = DataFrame(
        SIC_CODE = sic_codes,
        COL_NUMBER = collect(1:n_sector),
    )
    iot_sut = (
        x_j = reshape(fill(SYNTHETIC_SECTOR_OUTPUT, n_sector), 1, n_sector),
        x_i = fill(SYNTHETIC_SECTOR_OUTPUT, n_sector),
        row_num = num_i,
        col_num = num_j,
        row_desc = desc_i,
        col_desc = desc_j,
        io_type = "IOT",
    )

    return (
        IOT_SUT = iot_sut,
        C_i_j = identity_concordance,
        C_i_sic = identity_concordance,
        C_j_sic = identity_concordance,
        C_i_sic_col = copy(sic_columns),
        C_j_sic_col = copy(sic_columns),
        num_i = num_i,
        num_j = num_j,
        desc_i = desc_i,
        desc_j = desc_j,
    )
end

function generate_country_io_inputs(world, data_root::AbstractString)
    for country in world.countries
        output_dir = joinpath(
            data_root,
            "IO", "EIO", "DEIO", country, string(SYNTHETIC_YEAR),
        )
        mkpath(output_dir)
        output_path = joinpath(output_dir, "data_20260827.jld2")
        nt_data_country_r = country_io_object(world, country)
        @save output_path nt_data_country_r
    end
    return nothing
end
