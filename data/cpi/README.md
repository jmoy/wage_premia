# State urban Consumer Price Index

[cpi_state_urban.csv](cpi_state_urban.csv) contains monthly general urban indices for states, union territories and All India from January 2017 through October 2026 (2024 = 100). [R/02_sample.R](../../R/02_sample.R) joins the index by state and income month, September 2024 through April 2026. The `status` field records whether the index is final, provisional or interpolated.

The source is the Ministry of Statistics and Programme Implementation (MoSPI), CPI press release annexures on e-Sankhyiki. Through December 2025 the series uses the 2012-base indices multiplied by the ratio of the geometric means of the 2024-base and 2012-base indices over 2025. The corresponding all-India factor is 0.5320. From January 2026 the series uses the published 2024-base indices. Replication starts from the linked CSV.

Before 2026, Arunachal Pradesh and Dadra & Nagar Haveli and Daman & Diu use the all-India series. Ladakh uses Jammu & Kashmir’s. Log-linear interpolation fills April and May 2020 and, for Manipur, Nagaland and Puducherry, June 2020.

## MoSPI releases

- [January 2026 release, linking method on pages 9–10](https://www.mospi.gov.in/uploads/latestreleasesfiles/1770893247472-Press%20Relase%20of%20CPI%20for%20Jan26.pdf)
- [February 2026 release, final January value](https://www.pib.gov.in/PressReleasePage.aspx?PRID=2238889&lang=1&reg=1)
- [March 2026 release](https://www.mospi.gov.in/uploads/latestreleasesfiles/1776078391571-Press_Release_of_CPI_March_2026.pdf)
- [April 2026 release](https://www.mospi.gov.in/uploads/PressRelease/CPI%20Press%20Release%20of%20April%202026.pdf)
- [May 2026 release](https://www.mospi.gov.in/uploads/latestReleases/latest_release_1781259853555_04875571-19f2-4830-9cad-3a1bfd5992e1_Press_Release_of_CPI_for_May_2026.pdf)
- [June 2026 release](https://www.mospi.gov.in/uploads/latestreleasesfiles/1783939158764-Press%20Release%20of%20CPI%20for%20June%202026.pdf)
- [July 2026 release](https://www.mospi.gov.in/uploads/latestReleases/latest_release_1786529680747_3113661d-1a2b-4b9a-af06-b340193ef9a0_Press_Release_CPI_July_2026.pdf)
- [August 2026 release](https://www.mospi.gov.in/uploads/latestReleases/latest_release_1789381904344_6c792dcf-8a9f-4fca-93d3-99d833bdb358_Press_Release_of_CPI_for_August_2026.pdf)
- [September 2026 release](https://www.mospi.gov.in/uploads/latestreleasesfiles/1791801549227-Press%20Release%20for%20the%20month%20of%20September,%202026.pdf)
- [October 2026 release](https://mospi.gov.in/uploads/latestreleasesfiles/1794480048335-Press%20Release%20of%20CPI%20for%20October%202026%20.pdf)
