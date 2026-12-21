/* 2 Model Score Code v3 - Subro - UPDATED FIELDS REV4 FINAL.sas */
LIBNAME CCDS ORACLE PATH=CDEP1 SCHEMA=BRFADM Authdomain=Oracle_Auth_CCDS;
%let refresh_output_path=/ere/local/shared/actuarial/Modeling/Claims/Resource Capacity/Subrogation Adjuster/2026 Refresh/Outputs;


/* get rid of invalid values when importing- ex: changes (InjuryLevelIncident,) to __InjuryLevelIncident___ */
options validvarname=v7;

/* REV4 schema compatibility helpers.
   These only rename a new-source field when it exists and the established
   downstream field name does not already exist. This allows old/new source
   workbooks to run during the field rollout without rename warnings/errors. */
%macro _rename_if_present(ds=, from=, to=);
    %local lib mem dsid fromnum tonum rc;
    %if %index(&ds,.) %then %do;
        %let lib=%upcase(%scan(&ds,1,.));
        %let mem=%scan(&ds,2,.);
    %end;
    %else %do;
        %let lib=WORK;
        %let mem=&ds;
    %end;

    %let dsid=%sysfunc(open(&lib..&mem,i));
    %if &dsid %then %do;
        %let fromnum=%sysfunc(varnum(&dsid,&from));
        %let tonum=%sysfunc(varnum(&dsid,&to));
        %let rc=%sysfunc(close(&dsid));

        %if &fromnum > 0 and &tonum = 0 %then %do;
            proc datasets lib=&lib nolist;
                modify &mem;
                rename &from=&to;
            quit;
        %end;
    %end;
%mend;

%macro _normalize_activity(ds=);
    %_rename_if_present(ds=&ds, from=CLM_NR,         to=ClaimNu);
    %_rename_if_present(ds=&ds, from=CLM_KEY,        to=ClaimKey);
    %_rename_if_present(ds=&ds, from=CLM_CNT,        to=ClaimCnt);
    %_rename_if_present(ds=&ds, from=JURIS_STATE_DC, to=JurisdictionST);
    %_rename_if_present(ds=&ds, from=CLM_CRT_DT,     to=CreateDt);
    %_rename_if_present(ds=&ds, from=STRT_DT,        to=AssignDt);
    %_rename_if_present(ds=&ds, from=END_DT,         to=ActEndDt);
    %_rename_if_present(ds=&ds, from=CLS_DT,         to=ClosedDt);
    %_rename_if_present(ds=&ds, from=StrtInPos,      to=StartDt);
    %_rename_if_present(ds=&ds, from=EMP_ID,         to=AdjNu);
    %_rename_if_present(ds=&ds, from=EMP_NM,         to=Adjuster_Name);
    %_rename_if_present(ds=&ds, from=RPT_ENTITY,     to=Adjuster_Team_Branch);
    %_rename_if_present(ds=&ds, from=REGION,         to=Adjuster_Team_Region);
    %_rename_if_present(ds=&ds, from=ADJ_GRP_DC,     to=Adjuster_User_Group);
    %_rename_if_present(ds=&ds, from=JOB_TTL_FULL,   to=Adjuster_Job_Title);
    %_rename_if_present(ds=&ds, from=JOB_TTL,        to=Adjuster_Work_Group);
    %_rename_if_present(ds=&ds, from=SPVS_NM,        to=Supervisor);
    %_rename_if_present(ds=&ds, from=SPVS_EMP_ID,    to=SupvNu);
    %_rename_if_present(ds=&ds, from=LOSS_DT,        to=LossDt);
    %_rename_if_present(ds=&ds, from=ACT_NTRL_ID,    to=Activity_Ntrl_ID);
    %_rename_if_present(ds=&ds, from=CLM_NTRL_ID,    to=Claim_NtrlID);
%mend;

%macro _normalize_template(ds=);
    %_rename_if_present(ds=&ds, from=REGION,       to=Adjuster_Region);
    %_rename_if_present(ds=&ds, from=RPT_ENTITY,   to=Adjuster_Team_Branch);
    %_rename_if_present(ds=&ds, from=SPVS_EMP_ID,  to=Supv_);
    %_rename_if_present(ds=&ds, from=SPVS_NM,      to=SupvNam);
    %_rename_if_present(ds=&ds, from=JOB_TTL,      to=Adj_Position);
    /* Confirmed mapping: Adj Number = EMP_ID; Adj Nm = EMP_NM. */
    %_rename_if_present(ds=&ds, from=EMP_ID,       to=Adj_Number);
    %_rename_if_present(ds=&ds, from=EMP_NM,       to=Adj_Nm);
    %_rename_if_present(ds=&ds, from=PayperiodEnd, to=PayPeriod_Ending);
    %_rename_if_present(ds=&ds, from=EmpIDPPE,     to=EmpPayPeriod);
%mend;

/* REV4 CORRECTED ACTIVITY INPUTS
   Restore the normal production-process inputs used by the original Step 2.
   Subro Activity.xlsx contains the New + Completed activity population.
   history Subro Open Activity Tasks.xlsx contains the Open activity population.
   The TESTING 2 Completed/New/Open files are NOT required by Step 2. */

PROC IMPORT DATAFILE='/ere/local/shared/actuarial/Share/Claims/WPC/Subrogation/Subro Activity.xlsx'
    DBMS=XLSX
    REPLACE
    OUT=Claim_Acts_New_Completed;
    GETNAMES=YES;
RUN;
%_normalize_activity(ds=Claim_Acts_New_Completed);

PROC IMPORT DATAFILE='/ere/local/shared/actuarial/Share/Claims/WPC/Subrogation/history Subro Open Activity Tasks.xlsx'
    DBMS=XLSX
    REPLACE
    OUT=Claim_Acts_Open;
    GETNAMES=YES;
RUN;
%_normalize_activity(ds=Claim_Acts_Open);

/* Step 2 only needs claim number + pay period to establish the claim universe.
   Keep the old two-source business logic while limiting the stacked data to
   the fields actually used for scoring-population selection. */
/* Normalize PayperiodEnd BEFORE stacking because one source imports it
   as character and the other as numeric. */

data Claim_Acts_New_Completed_PP;
    set Claim_Acts_New_Completed
        (keep=ClaimNu PayperiodEnd);

    length PayPeriodString $20.;
    PayPeriodString = compress(vvalue(PayperiodEnd));

    keep ClaimNu PayPeriodString;
run;


data Claim_Acts_Open_PP;
    set Claim_Acts_Open
        (keep=ClaimNu PayperiodEnd);

    length PayPeriodString $20.;
    PayPeriodString = compress(vvalue(PayperiodEnd));

    keep ClaimNu PayPeriodString;
run;


/* Stack only after both sources have the same schema */
data Subro_Claim_Activity;
    set Claim_Acts_New_Completed_PP
        Claim_Acts_Open_PP;

    format payperioddate MMDDYY10.;

    payperioddate =
        mdy(
            input(substr(PayPeriodString,5,2),2.),
            input(substr(PayPeriodString,7,2),2.),
            input(substr(PayPeriodString,1,4),4.)
        );
run;

/*create table of claim numbers and IDs - 78,812*/
Proc Sql;
create table Subro_Claims as 
	Select Distinct
		   SC.ClaimNu as CLM_NR
		  ,C.CLM_NTRL_ID
	From
		work.Subro_Claim_Activity SC
 		left join ccds.CLM C on SC.ClaimNu = C.CLM_NR and C.CRNT_REC_IN = 'Y' and C.REC_RET_IN = 'N'
	Where
		SC.Payperioddate >= mdy(01,01,2023)
		and SC.ClaimNu not like '10%' /*Remove Old CMS claims - only a handful of them and they cause a lot of issues due to not having all the same data as ECC claims*/
		and SC.ClaimNu not like '010%'
		and SC.ClaimNu not like '500%'
		and SC.ClaimNu not like '000%'
;
quit;

/*Create macros and such for passing Subro_Claims directly into Oracle queries*/
DATA Update_Claims;
	SET Subro_Claims NOBS=TOTOBS;
	RETAIN Counter Bin;

	FORMAT Bin 3.;
	FORMAT Counter 4.;

		 IF _N_ = 1 		THEN counter=1;
	ELSE IF counter >= 1000 THEN counter=1;
							ELSE counter+1;

		 IF _N_ = 1        	THEN bin=1;
    ELSE IF counter = 1    	THEN bin+1;
                            ELSE bin+0;

	/* Add commas between claim numbers */
	IF counter > 1 THEN CLM_ID = compress(","||"'"||CLM_NR||"'");
		ELSE CLM_ID = compress("'"||CLM_NR||"'");

RUN;

/* Identify how many bins the claim listing has been divided into */
PROC SQL NOPRINT;
	
	SELECT 
		MAX(bin) 
	INTO 
		:bins
	FROM 
		Update_Claims;

QUIT;

/* Turn off certain Macro log entries to keep the size managable */
OPTIONS NOMACROGEN NOMLOGIC NONOTES MSGLEVEL=N;

/* Divide list of updated claims into bins */
%MACRO CreateBins;
	PROC DATASETS LIB=work NOLIST;
        DELETE allbins;
	QUIT;
	RUN;

	%DO i=1 %TO &bins.;
		DATA bin&i.;
			SET Update_Claims;
			WHERE bin = &i.;
			KEEP bin CLM_ID;
		RUN;

		PROC TRANSPOSE DATA=bin&i. 
			OUT=bin&i.t (DROP=_name_) PREFIX=CLM_ID;
			BY BIN;
			VAR CLM_ID;
		RUN;

		PROC APPEND DATA=bin&i.t OUT=allbins FORCE;
		RUN;

		%IF &i.>&bins. %THEN 
			%DO;
				PROC DATASETS LIB=work NOLIST;
				DELETE bin: ;
				QUIT;
				RUN;
			%END;
	%END;

%MEND CreateBins;
%CreateBins;

PROC CONTENTS DATA=allbins NOPRINT 
	OUT=allbins_contents(KEEP=name varnum);
RUN;

PROC SORT DATA=allbins_contents;
    BY varnum;
RUN;

PROC SQL NOPRINT;
    SELECT MAX(varnum)-1 INTO : nclaims
    FROM allbins_contents
    ;
QUIT;
RUN;

/* Create claims list strings that will be passed to
   ORACLE CCDS database */
DATA allbins;
    SET  allbins;
        FORMAT claims $32000.;

        claims = CLM_ID1;

        %MACRO addclaim;
            %DO i=2 %TO &nclaims.;
                claims = COMPRESS(claims||CLM_ID&i.);
            %END;
        %MEND;
        %addclaim;
RUN;

/* Set each claim list as a variable that will be used to pass
   series of claim numbers to Oracle */
DATA _NULL_;
	SET allbins;
	CALL SYMPUT(COMPRESS('claim_list'||bin),claims);
RUN;


/*1. Grab CLM table data from Subro Claims list*/
%MACRO PullData;

	/* Using the bins of claim numbers defined in the previous
	   step, pull the data for the claims from CCDS */
	%DO i=1 %TO &bins.;

		/* -------------------------------------------------------------------------------- */
		/* IMPORT DATA FROM CCDS															*/
		/* -------------------------------------------------------------------------------- */
		PROC SQL NOPRINT;
			CONNECT USING CCDS;
			Create table _Subro_Claim_Dtls as
			Select * from connection to CCDS
				(Select distinct
					 C.CLM_NR
					,C.CLM_NTRL_ID
					,Case When C.JURIS_STATE_DC in ('IL','IN','KY','MD','NY','NC','OH','PA','TN','VA','WV','WI','DC') then C.JURIS_STATE_DC else 'Other' end as Juris_State
					,max(
						case
							when substr(P.PRDC_CD,2,1) = 'A' then 'PA'
							when substr(P.PRDC_CD,2,1) = 'B' then 'MD'
							when substr(P.PRDC_CD,2,1) = 'C' then 'DC'
							when substr(P.PRDC_CD,2,1) = 'D' then 'VA'
							when substr(P.PRDC_CD,2,1) = 'E' then 'WV'
							when substr(P.PRDC_CD,2,1) = 'F' then 'IN'
							when substr(P.PRDC_CD,2,1) = 'G' then 'OH'
							when substr(P.PRDC_CD,2,1) = 'H' then 'TN'
							when substr(P.PRDC_CD,2,1) = 'J' then 'NC'
							when substr(P.PRDC_CD,2,1) = 'N' then 'NY'
							when substr(P.PRDC_CD,2,1) = 'R' then 'FL'
							when substr(P.PRDC_CD,2,1) = 'M' then 'IL'
							when substr(P.PRDC_CD,2,1) = 'W' then 'WI'
							when substr(P.PRDC_CD,2,1) = 'K' then 'KY'
							else 'XX'
						end
					 ) as Policy_State
					,Case When C.LOSS_CAUS_DC = 'CollisionFourPlusVeh' Then 1 else 0 end as Coll_4PlusVeh_LC
					,Case When C.LOSS_CAUS_DC in ('CollisionWithBicycle','CollisionWithMotorcycle','CollisionWithPedestrian') Then 1 else 0 end as Coll_Bike_Pedest_Motor_LC
					,Case When C.LOSS_CAUS_DC = 'FallingOrMovingObject' Then 1 else 0 end as Fall_Move_Object_LC
					,Case When C.LOSS_CAUS_DC in ('FireSmokeExplosion','Fire','FireSmoke') Then 1 else 0 end as Fire_Smoke_Explsn_LC
					,Case When C.LOSS_CAUS_DC = 'Other' Then 1 else 0 end as Other_LC
					,Case When C.LOSS_CAUS_DC = 'SewerandDrain' Then 1 else 0 end as Sewer_Drain_LC
					,Case When C.LOSS_CAUS_DC = 'TheftMissingLost' Then 1 else 0 end as Theft_Mssng_Lost_LC
					,Case When C.LOSS_CAUS_DC = 'TheftOfEntireVehicle' Then 1 else 0 end as Theft_Veh_LC
					,Case When C.LOSS_CAUS_DC = 'VandalismRiotCivilCommtn' Then 1 else 0 end as Vandalism_LC
					,Case When C.LOSS_CAUS_DC = 'Vehicle' Then 1 else 0 end as Vehicle_LC
					,Case When C.LOSS_CAUS_DC = 'VehicleMovingObject' Then 1 else 0 end as Veh_Move_Object_LC
					,Case When C.LOSS_CAUS_DC = 'Wind' Then 1 else 0 end as Wind_LC
					,Case When C.LOSS_CAUS_DC = 'CollisionClmntRearEndInsd' Then 1 else 0 end as Coll_Clmnt_RE_Insd_LC
					,Case When SS.SUBRO_FLT_RT_TYP_DC in ('CarrierAccepted100','Accepted100PCT') then 1 else 0 end as Fault_Acptd
					,MIN(A.ASGN_DT) as Clm_Sub_Strt
				From
					BRFADM.CLM C
					Left Join BRFADM.ACT A on C.CLM_NTRL_ID = A.CLM_NTRL_ID and A.CRNT_REC_IN = 'Y' and A.REC_RET_IN = 'N'
					Left Join BRFADM.ACT_PTTRN AP on A.ACT_PTTRN_NTRL_ID = AP.ACT_PTTRN_NTRL_ID and AP.CRNT_REC_IN = 'Y' and AP.REC_RET_IN = 'N'
					Left Join BRFADM.SUBRO_SUMY SS on C.CLM_NTRL_ID = SS.CLM_NTRL_ID and SS.CRNT_REC_IN = 'Y' and SS.REC_RET_IN = 'N'
					Left Join BRFADM.POL P on C.POL_NTRL_ID = P.POL_NTRL_ID and P.CRNT_REC_IN = 'Y' and P.REC_RET_IN = 'N'
					Left Join BRFADM.SUBRO S on SS.SUBRO_SUMY_NTRL_ID = S.SUBRO_SUMY_NTRL_ID and S.CRNT_REC_IN = 'Y' and S.REC_RET_IN = 'N'
				Where
					C.CRNT_REC_IN = 'Y'
					and C.REC_RET_IN = 'N'
					and C.CLM_NR in (&&claim_list&i.)
				Group By
					 C.CLM_NR
					,C.CLM_NTRL_ID
					,C.JURIS_STATE_DC
					,C.LOSS_CAUS_DC
					,SS.SUBRO_FLT_RT_TYP_DC
				Order By
					C.CLM_NR
			);
			DISCONNECT FROM CCDS;
			Quit;

		PROC APPEND DATA=Work._Subro_Claim_Dtls OUT=Subro_Claim_Dtls FORCE;
		RUN;

		%END;
	
	/* Delete temporary datasets */
	PROC DATASETS LIB=work NOLIST;
		DELETE 	_: ;
	QUIT;
	RUN;

%MEND PullData;
%PullData;

/*2. Document Counts */
Proc SQL; 
CONNECT USING CCDS;
create table DOCS as 
Select * from connection to CCDS
(
	Select
		 DOC_NTRL_ID
		,CLM_NTRL_ID
		,CRNT_REC_IN
		,REC_RET_IN
	From
		BRFADM.DOC
);
DISCONNECT FROM CCDS;
quit;


Proc Sql;
create table Docs_All as 
	Select
		  Count(*) as Total_Docs
		 ,SC.CLM_NTRL_ID
	From
		Subro_Claims SC
		Left Join DOCs D on SC.CLM_NTRL_ID = D.CLM_NTRL_ID and D.CRNT_REC_IN = 'Y' and D.REC_RET_IN = 'N'
	Group By
		 SC.CLM_NTRL_ID
;
quit;

/*Make sure CCDS connection is still active for automated run*/
LIBNAME CCDS ORACLE PATH=CDEP1 SCHEMA=BRFADM Authdomain=Oracle_Auth_CCDS;

/*3. Claim Cost*/
%MACRO PullData;

	/* Using the bins of claim numbers defined in the previous
	   step, pull the data for the claims from CCDS */
	%DO i=1 %TO &bins.;

		/* -------------------------------------------------------------------------------- */
		/* IMPORT DATA FROM CCDS															*/
		/* -------------------------------------------------------------------------------- */
		PROC SQL NOPRINT;
			CONNECT USING CCDS;
		Create table Work._Claim_Cost as
		Select * from connection to CCDS	
			(Select 
				 C.CLM_NR
				,C.CLM_NTRL_ID
				,(SUM(CASE WHEN T.SBTYP_CD = 25317 /*Payment*/
					AND T.CST_TYP_CD= 25295 /*ClaimCost*/
					AND T.STT_CD IN(25225,25228,25224,25226,25220,25219,25217,25227,25218) /*(Submitted, Voided, Stopped, Submitting, Recoded,PendingVoid,PendingStop,Transferred,PendingTransfer)*/
					THEN TLI.TXN_AM ELSE 0 END)
					-
				  Sum(case when T.SBTYP_CD = 25318 /*Recovery*/
				  	and T.RCVRY_CAT_CD = 25313 /*Salvage*/
				 	and T.STT_CD IN(25225,25228,25224,25226,25220,25219,25217,25227,25218) /*(Submitted, Voided, Stopped, Submitting, Recoded,PendingVoid,PendingStop,Transferred,PendingTransfer)*/
				  	then TLI.TXN_AM else 0 end))
				as CLAIMCOST
			From
				BRFADM.CLM C
				Left Join BRFADM.TXN T on C.CLM_NTRL_ID = T.CLM_NTRL_ID and T.CRNT_REC_IN = 'Y' and T.REC_RET_IN = 'N'
				Left Join BRFADM.TXN_LN_ITM TLI on T.TXN_NTRL_ID = TLI.TXN_NTRL_ID and TLI.CRNT_REC_IN = 'Y' and TLI.REC_RET_IN = 'N'
			Where
				C.CRNT_REC_IN = 'Y'
				and C.REC_RET_IN = 'N'
				and C.CLM_NR in (&&claim_list&i.)
			Group By
				 C.CLM_NR
				,C.CLM_NTRL_ID
		);
		DISCONNECT FROM CCDS;
		quit;

		PROC APPEND DATA=Work._Claim_Cost OUT=Subro_Claim_Cost FORCE;
		RUN;

		%END;
	
	/* Delete temporary datasets */
	PROC DATASETS LIB=work NOLIST;
		DELETE 	_: ;
	QUIT;
	RUN;

%MEND PullData;
%PullData;

/*4. Claimant Carrier info*/
%MACRO PullData;

	/* Using the bins of claim numbers defined in the previous
	   step, pull the data for the claims from CCDS */
	%DO i=1 %TO &bins.;

		/* -------------------------------------------------------------------------------- */
		/* IMPORT DATA FROM CCDS															*/
		/* -------------------------------------------------------------------------------- */
		PROC SQL NOPRINT;
			CONNECT USING CCDS;
		Create table Work._CC_Info as
		Select * from connection to CCDS	
			(Select 
				  C.CLM_NR
				 ,C.CLM_NTRL_ID
				 ,Case When lower(CN2.CNTC_NM) in ('usaa','usaa ins','usaa insurance') then 1 else 0 end as USAA
				 ,Case When lower(CN2.CNTC_NM) in ('geico','geico ins','geico insurance','geico insurance company','geico teams','gieco') then 1 else 0 end as Geico
				 ,Case When lower(CN2.CNTC_NM) in ('allstate','all state','allstate insurance','allstate ins','all state insurance','allstate insurance company') then 1 else 0 end as Allstate
				 ,Case When lower(CN2.CNTC_NM) in ('progressive','progressive insurance','progressive ins','progessive','progressive insurance co','progressive insurance company','progressive insurance group','progressive srcp') then 1 else 0 end as Progressive
				 ,Case When lower(CN2.CNTC_NM) in ('liberty mutual','liberty mutual insurance','liberty mutual ins','liberty','liberty mutal','liberty mutual insurance company') then 1 else 0 end as Liberty_Mutual
				 ,Case When lower(CN2.CNTC_NM) in ('state farm','state farm insurance','state farm ins','statefarm','statefarm ins','statefarm insurance','statefarm insurance company') then 1 else 0 end as State_Farm
				 ,Case When lower(CN2.CNTC_NM) in ('nationwide','nationwide insurance','nation wide','nationwide ins','nationwide insurance co','nationwide mutual insurance company') then 1 else 0 end as Nationwide
				 ,Case When lower(CN2.CNTC_NM) in ('travelers','travelers insurance','travelers indemnity company','travelers ins','travelers insurance','travelers insurance co','travelers insurance company','travellers') then 1 else 0 end as Travelers
				 ,Case When lower(CN2.CNTC_NM) in ('national general','national general insurance') then 1 else 0 end as Nat_General
				 ,Case When lower(CN2.CNTC_NM) in ('the general','the general ins','the general insurance') then 1 else 0 end as The_General
				 ,Case When lower(CN2.CNTC_NM) in ('safe auto','safeco','safe auto ins','safe auto insurance','safeauto','safe co') then 1 else 0 end as Safe_Auto
				 ,Case When lower(CN2.CNTC_NM) in ('aaa','aaa insurance') then 1 else 0 end as AAA
				 ,Case When lower(CN2.CNTC_NM) in ('farmers insurance','farmers','farmers ins','farmers insurance exchange') then 1 else 0 end as Farmers
				 ,Case When lower(CN2.CNTC_NM) in ('erie insurance','erie insurance group','erie','erie ins') then 1 else 0 end as Erie
				 ,Case When lower(CN2.CNTC_NM) in ('agency','agency ins','agency insurance','agency insurance company','agency insurance company of maryland','agency insurance company of md','agency insurance of maryland','agency insurance of md','aic','aic insurance') Then 1 else 0 end as Agency_Ins
				 ,Case When lower(CN2.CNTC_NM) in ('american family insurance','american family insurance co','american family mutual insurance company') Then 1 else 0 end as American_Family
				 ,Case When lower(CN2.CNTC_NM) in ('bristol west','bristol west ins','bristol west insurance','bristol west insurance company') Then 1 else 0 end as Bristol
				 ,Case When lower(CN2.CNTC_NM) in ('grange','grange indemnity','grange ins','grange insurance','grange insurance company','grange mutual casualty company') Then 1 else 0 end as Grange
				 ,Case When lower(CN2.CNTC_NM) in ('sedgwick','sedgwick claims','sedgwick claims management','sedgwick claims management services inc','sedgwick ins','sedgwick insurance') Then 1 else 0 end as Sedgwick
				 ,Case When lower(CN2.CNTC_NM) in ('selective insurance','selective insurance co','selective insurance company of america','selective ins','selective') Then 1 else 0 end as Selective
			From
				BRFADM.CLM C
				Left Join BRFADM.SUBRO_SUMY SS on C.CLM_NTRL_ID = SS.CLM_NTRL_ID and SS.CRNT_REC_IN = 'Y' and SS.REC_RET_IN = 'N'
				Left Join BRFADM.SUBRO_ADVRS_PARTY SAP on SS.SUBRO_SUMY_NTRL_ID = SAP.SUBRO_SUMY_ID and SAP.CRNT_REC_IN = 'Y' and SAP.REC_RET_IN = 'N'
				Left Join BRFADM.CNTC CN on SAP.ADVRS_PARTY_ID = CN.CNTC_NTRL_ID and CN.CRNT_REC_IN = 'Y' and CN.REC_RET_IN = 'N'
				Left Join BRFADM.CNTC_CNTC CNCN on CN.CNTC_NTRL_ID = CNCN.SRC_CNTC_ID and CNCN.CRNT_REC_IN = 'Y' and CNCN.REC_RET_IN = 'N'
				Left Join BRFADM.CNTC CN2 on CNCN.REL_CNTC_ID = CN2.CNTC_NTRL_ID and CN2.CRNT_REC_IN = 'Y' and CN2.REC_RET_IN = 'N'
			Where
				C.CRNT_REC_IN = 'Y'
				and C.REC_RET_IN = 'N'
				and CN2.SBTYP_DC = 'Company'
				and CNCN.REL_TYP_DC = 'ThirdPartyInsurer'
				and C.CLM_NR in (&&claim_list&i.)
		);
		DISCONNECT FROM CCDS;
		quit;

		PROC APPEND DATA=Work._CC_INFO OUT=CC_INFO FORCE;
		RUN;

		%END;
	
	/* Delete temporary datasets */
	PROC DATASETS LIB=work NOLIST;
		DELETE 	_: ;
	QUIT;
	RUN;

%MEND PullData;
%PullData;

/*Make sure CCDS connection is still active for automated run*/
LIBNAME CCDS ORACLE PATH=CDEP1 SCHEMA=BRFADM Authdomain=Oracle_Auth_CCDS;
/*5. Exposure counts*/
Proc SQL;
Create table Expsr as
	Select 
		 SC.CLM_NR
		,SC.CLM_NTRL_ID
		,SUM(Case When E.EXPSR_TYP_DC = 'VehicleDamage' Then 1 Else 0 end) as Veh_DMG_EXP
		,SUM(Case When E.EXPSR_TYP_DC = 'GeneralDamage' Then 1 Else 0 end) as Gen_DMG_EXP
		,SUM(Case When E.EXPSR_TYP_DC = 'LivingExpenses' Then 1 Else 0 end) as Living_Exp_EXP
		,SUM(Case When E.EXPSR_TYP_DC = 'PropertyDamage' Then 1 Else 0 end) as Prop_DMG_EXP
		,SUM(Case When E.EXPSR_TYP_DC = 'OtherStructure' Then 1 Else 0 end) as Other_Strct_EXP
		,SUM(Case When E.EXPSR_TYP_DC = 'LossOfUseDamage' Then 1 Else 0 end) as Loss_Use_EXP
		,SUM(Case When E.EXPSR_TYP_DC = 'WCInjuryDamage' Then 1 Else 0 end) as WC_INJ_EXP
	From
		Subro_Claims SC
		Left Join ccds.EXPSR E on SC.CLM_NTRL_ID = E.CLM_NTRL_ID and E.CRNT_REC_In = 'Y' and E.REC_RET_IN = 'N'
	Group By
		 SC.CLM_NR
		,SC.CLM_NTRL_ID 
;
Quit;

/*6. Salvage present*/
Proc SQL;
Create table Salvage as
Select
	 SC.CLM_NR
	,SC.CLM_NTRL_ID
From 
	Subro_Claims SC
	Left Join ccds.INCID I on SC.CLM_NTRL_ID = I.CLM_NTRL_ID and I.CRNT_REC_IN = 'Y' and I.REC_RET_IN = 'N'
	Left Join ccds.SVC_REQ SR on I.INCID_NTRL_ID = SR.INCID_NTRL_ID and SR.CRNT_REC_IN = 'Y'
	Left Join ccds.SVC_REQ_INSTR SRI on SR.SVC_REQ_NTRL_ID = SRI.SVC_REQ_NTRL_ID and SRI.CRNT_REC_IN = 'Y'
	Left Join ccds.SVC_REQ_INSTR_SVC SRIS on SRI.SVC_REQ_INSTR_NTRL_ID = SRIS.SVC_REQ_INSTR_NTRL_ID and SRIS.CRNT_REC_IN = 'Y'
	Left Join ccds.SPCL_SVC SS on SRIS.SPCL_SVC_NTRL_ID = SS.SPCL_SVC_NTRL_ID and SS.CRNT_REC_IN = 'Y'
Where
	SS.SVC_TYP_DC = 'Salvage'
;
Quit;

/*Make sure CCDS connection is still active for automated run*/
LIBNAME CCDS ORACLE PATH=CDEP1 SCHEMA=BRFADM Authdomain=Oracle_Auth_CCDS;
/*7. Second Look used?*/
Proc Sql;
create table Scnd_Lk as 
	Select 
		  SC.CLM_NR
		 ,SC.CLM_NTRL_ID
	From
		Subro_Claims SC
		Left Join ccds.SUBRO_SUMY SS on SC.CLM_NTRL_ID = SS.CLM_NTRL_ID and SS.CRNT_REC_IN = 'Y' and SS.REC_RET_IN = 'N'
		Inner Join ccds.SUBRO_VNDR SV on SS.SUBRO_SUMY_NTRL_ID = SV.SUBRO_SUMY_NTRL_ID and SV.CRNT_REC_IN = 'Y' and SV.REC_RET_IN = 'N'
		Left Join ccds.CNTC CN on SV.VNDR_CNTC_NTRL_ID = CN.CNTC_NTRL_ID and CN.CRNT_REC_IN = 'Y' and CN.REC_RET_IN = 'N'
	Where
		lower(CN.CNTC_NM) like 'second%' or lower(CN.CNTC_NM) like '2nd%'
;
quit;

/*8. Insd Vehicle Details*/
%MACRO PullData;

	/* Using the bins of claim numbers defined in the previous
	   step, pull the data for the claims from CCDS */
	%DO i=1 %TO &bins.;

		/* -------------------------------------------------------------------------------- */
		/* IMPORT DATA FROM CCDS															*/
		/* -------------------------------------------------------------------------------- */
		PROC SQL NOPRINT;
			CONNECT USING CCDS;
		Create table Work._Veh_Dtls as
		Select * from connection to CCDS	
			(Select
				 C.CLM_NTRL_ID
				,I.APPR_TYP_DC
				,I.COL_PNT_TYP_DC
				,Case When I.SCNDY_COL_PNT_DC is not null Then 1 Else 0 end as Scndry_Coll
				,extract(year from SYSDATE) - V.MFR_YR as Veh_Age
			From
				BRFADM.CLM C
				Left Join BRFADM.INCID I on C.CLM_NTRL_ID = I.CLM_NTRL_ID and I.CRNT_REC_IN = 'Y' and I.REC_RET_IN = 'N'
				Left Join BRFADM.VEH V on I.VEH_NTRL_ID = V.VEH_NTRL_ID and V.CRNT_REC_IN = 'Y' and V.REC_RET_IN = 'N'
			Where
				I.LOSS_PARTY_DC = 'InsuredLoss'
				and I.SBTYP_DC = 'VehicleIncident'
				and C.CRNT_REC_IN = 'Y'
				and C.REC_RET_IN = 'N'
				and C.CLM_NR in (&&claim_list&i.)
		);
		DISCONNECT FROM CCDS;
		quit;

		PROC APPEND DATA=Work._Veh_Dtls OUT=Insd_Veh_Dtls FORCE;
		RUN;

		%END;
	
	/* Delete temporary datasets */
	PROC DATASETS LIB=work NOLIST;
		DELETE 	_: ;
	QUIT;
	RUN;

%MEND PullData;
%PullData;

/*Make sure CCDS connection is still active for automated run*/
LIBNAME CCDS ORACLE PATH=CDEP1 SCHEMA=BRFADM Authdomain=Oracle_Auth_CCDS;
/*9. Activities*/
%MACRO PullData;

	/* Using the bins of claim numbers defined in the previous
	   step, pull the data for the claims from CCDS */
	%DO i=1 %TO &bins.;

		/* -------------------------------------------------------------------------------- */
		/* IMPORT DATA FROM CCDS															*/
		/* -------------------------------------------------------------------------------- */
		PROC SQL NOPRINT;
			CONNECT USING CCDS;
		Create table Work._Acts_ as
		Select * from connection to CCDS	
			(Select Distinct
				 A.CLM_NTRL_ID
				,A.ACT_NTRL_ID
				,A.CRT_DT
			From
				BRFADM.CLM C
				Left Join BRFADM.ACT A on C.CLM_NTRL_ID = A.CLM_NTRL_ID and A.CRNT_REC_IN = 'Y' and A.REC_RET_IN = 'N'
			Where
				C.CRNT_REC_IN = 'Y'
				and C.REC_RET_IN = 'N'
				and C.CLM_NR in (&&claim_list&i.)
		);
		DISCONNECT FROM CCDS;
		quit;

		PROC APPEND DATA=Work._Acts_ OUT=acts_base FORCE;
		RUN;

		%END;
	
	/* Delete temporary datasets */
	PROC DATASETS LIB=work NOLIST;
		DELETE 	_: ;
	QUIT;
	RUN;

%MEND PullData;
%PullData;

/*9a. Acts counts*/
Proc Sql;
Create Table acts_counts as
Select
	 SUM(Case When AB.CRT_DT <= SCD.CLM_SUB_STRT Then 1 Else 0 End) as Ttl_Acts
	,SCD.CLM_NTRL_ID
From
	subro_claim_dtls scd
	left join acts_base ab on scd.clm_ntrl_id = ab.clm_ntrl_id
Group By
	SCD.CLM_NTRL_ID
;
run;

/*Make sure CCDS connection is still active for automated run*/
LIBNAME CCDS ORACLE PATH=CDEP1 SCHEMA=BRFADM Authdomain=Oracle_Auth_CCDS;
/*10. Arb Forums Used*/
Proc SQL;
Create table Arb as
	Select distinct
		 SC.CLM_NR
		,SC.CLM_NTRL_ID
	From
		Subro_Claims SC
		Left Join ccds.SUBRO_SUMY SS on SC.CLM_NTRL_ID = SS.CLM_NTRL_ID and SS.CRNT_REC_IN = 'Y' and SS.REC_RET_IN = 'N'
		Inner Join ccds.ARBTR_DTL AD on SS.ARBTR_DTL_NTRL_ID = AD.ARBTR_DTL_NTRL_ID and AD.CRNT_REC_IN = 'Y' and AD.REC_RET_IN = 'N'
;
Quit;

/*11. Create claims details table from all previous steps*/
Proc SQL;
Create Table Details as
Select
	 *
	,Case When S.CLM_NTRL_ID is not null Then 1 Else 0 End as Slvg
	,Case When SL.CLM_NTRL_ID is not null Then 1 Else 0 End as Scnd_Look
	,Case When A.CLM_NTRL_ID is not null Then 1 Else 0 End as Arb_Frm_Used
From
	Subro_Claims SC
	Left Join Subro_Claim_Dtls SCD on SC.CLM_NTRL_ID = SCD.CLM_NTRL_ID
	Left Join Docs_All DA on SC.CLM_NTRL_ID = DA.CLM_NTRL_ID
	Left Join CC_Info CI on SC.CLM_NTRL_ID = CI.CLM_NTRL_ID
	Left Join Expsr E on SC.CLM_NTRL_ID = E.CLM_NTRL_ID
	Left Join Salvage S on SC.CLM_NTRL_ID = S.CLM_NTRL_ID
	Left Join Acts_Counts AC on SC.CLM_NTRL_ID = AC.CLM_NTRL_ID
	Left Join Insd_Veh_Dtls IVD on SC.CLM_NTRL_ID = IVD.CLM_NTRL_ID
	Left Join Scnd_Lk SL on SC.CLM_NTRL_ID = SL.CLM_NTRL_ID
	Left Join Subro_Claim_Cost SCC on SC.CLM_NTRL_ID = SCC.CLM_NTRL_ID
	Left Join Arb A on SC.CLM_NTRL_ID = A.CLM_NTRL_ID
Order by
	SC.CLM_NR Desc
;
quit;

/*11a. Remove dupes - A few dupes due to multiple Insured veh on accident - ok to restrict to one as the only difference is veh age*/
Proc Sort
	Data=Details Out=Details nodupkey;
	by CLM_NR;
run;

/*11b. Drop a few columns*/
data Details (DROP=row_number CLM_SUB_STRT CLM_NTRL_ID);
	set Details;
run;

/*11c. Replace null numeric fields with 0*/
data Details;
   set Details;
   array variablesOfInterest _numeric_;
   do over variablesOfInterest;
      if variablesOfInterest=. then variablesOfInterest=0;
   end;
run;

/*12. Export - REV4 output remains in 2026 Refresh/Outputs */
OPTIONS NOTES;
%macro ExportCustom();

    /* Default to production/shared output when run standalone.
       If FLAG was supplied externally, preserve that value. */
    %if not %symexist(flag) %then %let flag=1;

    %if &flag. = 1 %then %do;

        /* production/shared output */
        proc export data=Details
            outfile="&refresh_output_path/SubroScoredClaims.csv"
            dbms=csv
            replace;
        run;

    %end;
    %else %do;

        /* alternate output path */
        proc export data=Details
            outfile="&output_path_csv/SubroScoredClaims.csv"
            dbms=csv
            replace;
        run;

    %end;

%mend ExportCustom;

%ExportCustom();









