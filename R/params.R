CPI_FILE <- "data/cpi/cpi_state_urban.csv"
INPUTS <- read.csv("data/raw_manifest.csv")
WAVES <- 34:38
WAVES_PER_YEAR <- 3
RECALL_MONTHS <- 4
THREADS <- 12
DUCKDB_MEMORY <- "8GB"

ACCEPTED <- "Accepted"; URBAN <- "URBAN"; MALE <- "M"
MEMBER <- c("Member of the household", "Immigrated")

# R regular salaried, C casual wage, T temporary salaried, S self-employed, N non-employed.
ARRANGEMENT <- c("Salaried - Permanent" = "R", "Daily Wage worker/ Casual labour" = "C",
                 "Salaried - Temporary" = "T", "Salaried - Temporary, not on digital platform" = "T",
                 "Digital platform based salaried temporary" = "T", "Self-employed" = "S",
                 "Self-employed not on digital platform" = "S", "Digital platform based self employed" = "S")
NONEMPLOYED <- c("Unemployed, willing and looking for a job",
                 "Unemployed, willing but not looking for a job",
                 "Unemployed, not willing and not looking for a job")
EMPLOYED <- "Employed"
UNCLASSIFIED <- c("Data Not Available", "Not Applicable", "Not Stated")
NONJOB <- c(UNCLASSIFIED, "Student", "Home Maker", "Retired/Aged")
MIN_AGE <- 18
AGE_LIMIT <- 66
AGE_BANDS <- c(MIN_AGE, 25, 35, 45, 55)
AGE_CENTRE <- 40
MIN_REPORTS <- 2
MIN_MOVERS <- 50
REFERENCE <- "S | Self Employed Entrepreneur | Retail Trade"
PUBLIC_ADMIN <- "R | White-Collar Professional Employees and Other Employees | Public Administrative Services"
FINANCE_CLERK <- "R | White Collar Clerical Employees | Financial Services"

CATS <- c("Rw", "Sb", "Rb", "So", "T", "C")   # Descending premium order defines upward moves.
BROAD <- c("Rw", "Sb", "Rb", "So", "Tw", "Tb", "C")
QUARTILES <- paste0("Q", 4:1)
WHITE_COLLAR <- c("White-Collar Professional Employees and Other Employees", "White Collar Clerical Employees", "Manager")
BUSINESS <- c("Businessman", "Qualified Self Employed Professionals")

EDUCATION <- c("No Education" = "primary or less", "Pre School" = "primary or less", "1st Std. Pass" = "primary or less",
               "2nd Std. Pass" = "primary or less", "3rd Std. Pass" = "primary or less", "4th Std. Pass" = "primary or less",
               "5th Std. Pass" = "primary or less", "6th Std. Pass" = "middle", "7th Std. Pass" = "middle",
               "8th Std. Pass" = "middle", "9th Std. Pass" = "middle", "10th Std. Pass" = "secondary",
               "11th Std. Pass" = "secondary", "12th Std. Pass" = "higher secondary", "Diploma" = "higher secondary",
               "Diploma / certificate course" = "higher secondary", "Graduate" = "graduate or more",
               "Post Graduate" = "graduate or more", "Ph.D / M.Phil" = "graduate or more")
EDU3 <- c("primary or less" = "below10", middle = "below10", secondary = "10to12",
          "higher secondary" = "10to12", "graduate or more" = "above12")
GRADUATE <- "graduate or more"
CASTE <- c(SC = "SC/ST", ST = "SC/ST", OBC = "OBC", "Upper Caste" = "intermediate/upper",
           "Intermediate Caste" = "intermediate/upper")
EDU_REF <- "higher secondary"
CASTE_REF <- "intermediate/upper"
TIERS <- unique(unname(EDU3))
MIN_STATE_TOWNS <- 8

SEED <- 20261104
TRACE_DRAWS <- 50
B_REFIT <- 200
MIN_WINDOWS <- 50
MAJOR_JOBS <- 15
NET_LABELS <- 36
NET_ALPHA <- 1e-4
NET_POW <- 0.55
