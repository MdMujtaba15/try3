from typing import List
import catboost as cb
from colorama import Fore
from datetime import datetime
from lob.base import BaseLOB
import numpy as np
import os
import pandas as pd
import shap
from utils import calculate_time, convert_path_to_lib, save_sas_log, handle_error


class Liability(BaseLOB):

    def get_lob_name(self):
        return "Liability"

    def get_script_names(self) -> List[str]:
        return [
            "1 Combine Hours and Counts Data.sas",
            "2 Model Score Code FINAL.sas",
            "4 Import and Prep Python Output FINAL.sas",
            "Model40",
        ]

    def get_output_file_names(self) -> List[str]:
        return [
            "QlikAdjustments_liab.xlsx",
            "QlikSuperfile_liab.xlsx",
            "QlikAdjustmentsSAS_liab.xlsx",
            "QlikSuperfileSAS_liab.xlsx",
        ]

    def initialize_variables_for_sas(self):
        # File present in "\\erieinsurance.com\local\Shared\Actuarial\Share\Claims\WPC\TESTING 2\Adj Prod by Liability_Template.xlsx"
        self.adj_filepath = os.path.join(
            *[
                f"{os.sep*2}erieinsurance.com",
                "local",
                "Shared",
                "Actuarial",
                "Share",
                "Claims",
                "WPC",
                "TESTING 2",
                "Adj Prod by Liability_Template.xlsx",
            ]
        )
        if self.path_type == "local":
            self.LiabAdj = self.lib_path
            self.LiabPr = self.lib_path
        else:
            self.LiabAdj = convert_path_to_lib(self.lib_path)

            prior_dt_path = os.path.abspath(
                os.path.join(
                    self.grand_dir,
                    self.get_lob_name(),
                    f"{self.year_prior}",
                    self.folder_dt_prior,
                )
            )
            self.LiabPr = convert_path_to_lib(prior_dt_path)
            src_code_path = f"/ere/local/shared/actuarial/Share/Claims/WPC/{self.get_lob_name()}/Score Code"
            self.static = f"{src_code_path}/Text Mining"
            self.SW_Claim = f"{src_code_path}/Text Mining/STEMWORDS_CLAIM_DETAILS.xlsx"
            self.Inj_Wd = f"{src_code_path}/Text Mining/INJURY_WORDS.xlsx"

    @calculate_time
    @handle_error
    def step_1(self):
        """
        lob: Liability
        script: 1 Combine Hours and Counts Data.sas
        """
        # creating library, that is to be used internally in the SAS script to be executed
        self.sas_client.saslib("LiabAdj", path=self.LiabAdj)

        # fetch code from the SAS Script
        with open(
            os.path.join(self.sas_scripts_path, "1 Combine Hours and Counts Data.sas")
        ) as file:
            code = file.read()

        # Submitting SAS code to the SASPY engine
        results_dict = self.sas_client.submit(code)
        sas_log = os.path.abspath(os.path.join(self.lob_output_dir, "Log_SAS1.txt"))
        save_sas_log(sas_log, results_dict["LOG"])

        # Checking whether the output generated in the designated folder or not.
        output_file_path = os.path.join(self.lob_output_dir, "hcoutput.sas7bdat")
        if os.path.isfile(output_file_path):
            self.logger.log("SAS script 1 executed successfully")
            self.logger.log(
                "Output file generated: hcoutput.sas7bdat", color=Fore.YELLOW
            )

    @calculate_time
    @handle_error
    def step_2(self):
        """
        lob: Liability
        script: 2 Model Score Code FINAL.sas
        """
        # creating libraries, that are to be used internally in the SAS script to be executed
        self.sas_client.saslib("LiabAdj", path=self.LiabAdj)
        self.sas_client.saslib("LiabPr", path=self.LiabPr)

        self.sas_client.saslib("static", path=self.static)
        self.sas_client.saslib("SW_Claim", engine="XLSX", path=self.SW_Claim)
        self.sas_client.saslib("Inj_Wd", engine="XLSX", path=self.Inj_Wd)

        # fetch code from the SAS Script
        with open(
            os.path.join(self.sas_scripts_path, "2 Model Score Code FINAL.sas")
        ) as file:
            code = file.read()

        folder_date = datetime.strptime(self.last_folder, "%m-%d-%Y")

        sheet_name = "liabiltyWLHours"
        self.logger.log(f"Reading sheet name: {sheet_name} from {self.adj_filepath}")
        adj_df = pd.read_excel(self.adj_filepath, sheet_name=sheet_name)
        self.logger.log(f"Retrieved columns: {adj_df.columns}")
        try:
            dates_col = adj_df["PayperiodEnd_dt"]
        except KeyError:
            self.logger.log(
                "Column PayperiodEnd_dt not found. Trying with PayPeriodEnd",
                color=Fore.RED,
            )
            dates_col = adj_df["PayperiodEnd_dt"].apply(
                lambda x: datetime.strptime(f"{x}", "%Y%m%d").strftime("%m/%d/%Y")
            )

        from_date = dates_col.min().strftime(r"%m/%d/%Y")
        to_date = dates_col.max().strftime(r"%m/%d/%Y")

        # passing the values of the different variables that are to be used internally inside the script
        sas_params = {
            "FolderDt": self.last_folder,
            "Month": folder_date.month,
            "Day": folder_date.day,
            "Year": folder_date.year,
            "YearPr": self.year_prior,
            "FolderDtPrior": self.folder_dt_prior,
            "flag": self.flag,
            "output_path_csv": self.LiabAdj,
            "from_date": from_date,
            "to_date": to_date,
        }
        self.logger.log(f"Input parameters to the script: {sas_params}")
        for param, val in sas_params.items():
            self.sas_client.symput(param, val)

        # Submitting SAS code to the SASPY engine
        results_dict = self.sas_client.submit(code)
        sas_log = os.path.abspath(os.path.join(self.lob_output_dir, "Log_SAS2.txt"))
        save_sas_log(sas_log, results_dict["LOG"])

        # Checking whether the output generated in the designated folder or not.
        output_file_paths = [
            os.path.join(self.lob_output_dir, file)
            for file in [
                "InternalServicesScored.sas7bdat",
                "InternalServicesScored.csv",
            ]
        ]
        if all(map(lambda path: os.path.isfile(path), output_file_paths)):
            self.logger.log("SAS script 2 executed successfully")
            self.logger.log(
                "Output file generated: InternalServicesScored.sas7bdat and InternalServicesScored.csv",
                color=Fore.YELLOW,
            )

    @calculate_time
    @handle_error
    def step_3(self):
        """
        lob: Liability
        script: 3 Python Scoring.exe
        """

        # os.chdir(dire)
        data_path = os.path.join(self.lob_output_dir, "InternalServicesScored.csv")
        self.logger.log("\nFetching Data - InternalServicesScored.csv")
        df1 = pd.read_csv(data_path)  # reading data

        # create key field to index and merge on shap results
        df1["KeyField"] = (
            df1["CLAIMNUMBER"].astype(str)
            + "-"
            + df1["EXPSR_NTRL_ID"].astype(str)
            + "-"
            + df1["USR_NM"].astype(str)
        )
        df1.set_index(["KeyField"], inplace=True)
        scoringdata = df1[
            [
                "InjuryLevelIncident",
                "legal_ind",
                "EXPSR_TIER_DC_grp",
                "CT_SCAN_IN",
                "TIER_TYP_DC_grp",
                "AGGR_LMT_Ind",
                "ContactCount",
                "FLG_TYP_DC_Ind",
                "PRIM_BODY_PART_TYP_Ind",
                "AdjusterRole",
                "USR_RPT_BRNCH_DC",
                "INSD_FLT_TYP_DC_grp",
                "frst_iso_send_dt_Ind",
                "SPCL_INVSTN_UNT_STT_DC",
                "FNOL_SRVY_IN",
                "TORT_OPT_Full_Ind",
                "EXPSR_TYP_DC_grp",
                "LIEN_IN",
                "AutoMidHighComplexity_Ind",
                "LC_CollisionMultiVeh",
                "HIT_AND_RUN_IN",
                "Out_Of_State_Ind",
                "HO_PNTV_DMG_CNT_IN",
                "Report_Lag",
                "Contact_Government",
                "LC_Weather",
                "Claimant_Under17_ind",
                "Contact_Doctor",
                "LC_TheftOfEntireVehicle",
                "Cycle_Time",
            ]
        ]

        self.logger.log("\nLoading Model40 from current location")

        modelh = cb.CatBoostRegressor()
        modelh.load_model(os.path.join(self.sas_scripts_path, "Model40"))

        self.logger.log("\nProcessing Data using Model")
        # Fill missing values without mixing numeric and string data types.
        # Numeric columns use -1; categorical/string columns use the string "-1".
        numeric_cols = scoringdata.select_dtypes(include=["number"]).columns
        non_numeric_cols = scoringdata.columns.difference(numeric_cols)

        scoringdata[numeric_cols] = scoringdata[numeric_cols].fillna(-1)
        scoringdata[non_numeric_cols] = scoringdata[non_numeric_cols].fillna("-1")

        # FLAG CATEGORICAL COLUMNS - NECESSARY TO UNLEACH CATBOOST POWER!
        categorical_features_indices = np.where(scoringdata.dtypes != np.float64)[0]

        # make it a test pool, run through model
        scrpl = cb.Pool(scoringdata, cat_features=categorical_features_indices)

        # DEPENDENT VARIABLE
        yCol = ["Cycle_Time"]
        # X VARIABLES - start with those that survived boruta
        xCol = [
            "InjuryLevelIncident",
            "legal_ind",
            "EXPSR_TIER_DC_grp",
            "CT_SCAN_IN",
            "TIER_TYP_DC_grp",
            "AGGR_LMT_Ind",
            "ContactCount",
            "FLG_TYP_DC_Ind",
            "PRIM_BODY_PART_TYP_Ind",
            "AdjusterRole",
            "USR_RPT_BRNCH_DC",
            "INSD_FLT_TYP_DC_grp",
            "frst_iso_send_dt_Ind",
            "SPCL_INVSTN_UNT_STT_DC",
            "FNOL_SRVY_IN",
            "TORT_OPT_Full_Ind",
            "EXPSR_TYP_DC_grp",
            "LIEN_IN",
            "AutoMidHighComplexity_Ind",
            "LC_CollisionMultiVeh",
            "HIT_AND_RUN_IN",
            "Out_Of_State_Ind",
            "HO_PNTV_DMG_CNT_IN",
            "Report_Lag",
            "Contact_Government",
            "LC_Weather",
            "Claimant_Under17_ind",
            "Contact_Doctor",
            "LC_TheftOfEntireVehicle",
        ]

        # CREATE X & Y DATA
        x = scoringdata[xCol]
        y = scoringdata[yCol]

        # score model - prob turns 0/1 (predict) to relative probability of 0 and 1
        pred = modelh.predict(scrpl)

        # append second column (likelihood of score) to dataset
        scoringdata["phat"] = pred[:]
        dfs2 = scoringdata[["phat"]]

        # MAKE SURE ALL Xs ARE PREPARED EXACTLY THE SAME WAY AS WHEN THE DATA WAS MODELED
        # THE RECORDS FROM THE ORIGINAL DATASET (df) AND "x series" MUST PRESERVE ORDER INTEGRITY (nth RECORD IN df & x must be the same)
        # CREATE A COPY OF ORIGINAL DATASET
        # MUST CONTAIN ALL RECORDS IN THE SAME ORDER AS THE "x series"
        scored = scoringdata.copy()

        # MAKE A PREDICTION ON ENTIRE Xs
        predAll = modelh.predict(x)

        # APPEND SCORE TO DATASET
        scored["pred"] = predAll[:]

        # make index a column so that can keep in merge below
        scored["drpno"] = scored.index
        scored = scored[["drpno", "pred"]]

        # CREATE A SHAP TREE EXPLAINER FOR THE MODEL
        explainer = shap.TreeExplainer(modelh)

        self.logger.log("\nFetching SHAP values")
        # CREATE SHAP VALUES FOR ALL Xs
        sValues = explainer.shap_values(x)

        # SUMMARIZE SHAP VALUES
        #         shap.summary_plot(sValues,x,max_display=x.shape[1])

        # OVERALL MEAN PREDICTIONS - ALL SHAP VALUES DEVIATE FROM THIS
        meanPred = explainer.expected_value

        # CONVERT SHAP VALUES TO DATAFRAME
        shapDf = pd.DataFrame(sValues, columns=[x.columns.tolist()])

        # ADD ON MEAN PREDICTION
        shapDf["baseline_mean"] = meanPred
        # shapDf.head()

        # IGNORE INDEX (NEED TO MAINTAIN ROW SORTING INTEGRITY HERE)
        scored.reset_index(drop=True, inplace=True)
        shapDf.reset_index(drop=True, inplace=True)
        # MERGE ON SHAP VALUES
        scoredShap = pd.concat([scored, shapDf], axis=1, sort=False)
        # scoredShap.head(10)

        counter = 0

        shap.force_plot(
            explainer.expected_value, sValues[counter, :], x.iloc[counter, :]
        )

        self.logger.log("\nExporting Output: model_shap.csv")

        output_file_path = os.path.join(self.lob_output_dir, "model_shap.csv")
        scoredShap.to_csv(output_file_path, index=True)

        # Checking whether the output generated in the designated folder or not.
        if os.path.isfile(output_file_path):
            self.logger.log("Python Model executed successfully")
            self.logger.log("Output file generated: model_shap.csv", color=Fore.YELLOW)

    @calculate_time
    @handle_error
    def step_4(self):
        """
        lob: Liability
        script: 4 Import and Prep Python Output FINAL.sas
        """

        # creating library to be used internally by the SAS script
        self.sas_client.saslib("LiabAdj", path=self.LiabAdj)

        folder_date = datetime.strptime(self.last_folder, "%m-%d-%Y")

        # passing the values of the different variables that are to be used internally inside the script
        sas_params = {
            "FolderDt": self.last_folder,
            "Month": folder_date.month,
            "Day": folder_date.day,
            "Year": folder_date.year,
            "flag": self.flag,
            "output_path_csv": self.LiabAdj,
        }
        self.logger.log(f"Input parameters to the script: {sas_params}")
        for param, val in sas_params.items():
            self.sas_client.symput(param, val)

        # fetching code from the script
        with open(
            os.path.join(
                self.sas_scripts_path, "4 Import and Prep Python Output FINAL.sas"
            )
        ) as file:
            code = file.read()

        # submitting code to SASPY engine
        results_dict = self.sas_client.submit(code)
        sas_log = os.path.abspath(os.path.join(self.lob_output_dir, "Log_SAS4.txt"))
        save_sas_log(sas_log, results_dict["LOG"])

        # Checking whether the output generated in the designated folder or not.
        output_file_paths = [
            os.path.join(self.lob_output_dir, file)
            for file in ["QlikAdjustments_liab.xlsx", "QlikSuperfile_liab.xlsx"]
        ]
        if all(map(lambda path: os.path.isfile(path), output_file_paths)):
            self.logger.log("SAS script 4 executed successfully")
            self.logger.log(
                "Output file generated: QlikAdjustments_liab.xlsx and QlikSuperfile_liab.xlsx",
                color=Fore.YELLOW,
            )
