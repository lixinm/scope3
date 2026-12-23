using Test, CSV, DataFrames, XLSX, Statistics
include(joinpath(@__DIR__, "..", "lib", "scope1_epa.jl"))

@testset "EPA facility totals do not duplicate individual gases" begin
    mktempdir() do root
        us = joinpath(root,"data","GHG","US")
        refs = joinpath(root,"data","tmp_files")
        mkpath(us)
        mkpath(refs)
        CSV.write(joinpath(refs,"bea_naics_2012_2017_concordance.csv"),
                  DataFrame(NAICS_2012=["123456"], BEA=["A"]))
        XLSX.writetable(joinpath(us,"f_NAISC.xlsx"),
                        DataFrame(GHGRP_ID=[1,2], NAICS_CODE=["123456","123456"]),
                        sheetname="2015")
        gas = DataFrame(GHGRP_ID=[1,1,1,2], FACTSET_ENTITY_ID=["X","X","X","Y"],
                        GHG_type=["CO2","CH4","GHG6","CO2"], g_f=[70.,30.,100.,999.])
        s = DataFrame(FACTSET_ENTITY_ID=["X","Y"], ISO_COUNTRY=["USA","USA"],
                      SECTOR_CODE=["A","A"], FACTSET_ENTITY_ID_SEGMENT_SUB=["X_u","Y_u"],
                      FF_SALES_modified_estimated_unconsolidated_cpq=[50.,50.])
        cdp = DataFrame(FACTSET_ENTITY_ID=["Y"],accounting_year=[2015])
        sectors = DataFrame(SECTOR_CODE=["A"], GHG6=[1000.], x=[1000.])
        for rows in ([1,2,3,4], [1,2,4])
            CSV.write(joinpath(us,"g_EPA_f_2015.csv"),gas[rows,:])
            nos = DataFrame(FACTSET_ENTITY_ID_SEGMENT_SUB=String[], SECTOR_CODE=String[],
                            g_S1=Float64[], FF_SALES_modified_estimated_unconsolidated_cpq=Float64[],
                            SOURCE_S1=String[])
            result = estimate_scope1_epa("USA",2015,s,s,nos,Dict("A"=>1.0),sectors,cdp,root,root;
                                         i_x_g_override=sectors)
            @test result.FACTSET_ENTITY_ID_SEGMENT_SUB == ["X_u"]
            @test result.g_S1 ≈ [100.0]
        end
    end
end
