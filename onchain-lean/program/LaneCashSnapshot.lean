import LaneCashWidths

namespace Program.LaneCashSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (Env)
open CollectSelected (Found)
open CollectPath (Valid)
open LaneCashSite (Site)
open LaneCashMissing (Denied)
open LaneCashInspect (Selected)
variable {s t u : SvmState} {ctx ip risk : Ptr} {e : Env} {a : Accounts} {rows : List Raw}
    {older : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found}

/-- The host decoder requires a canonical trailing Boolean. Both account
lengths are checked on the executable path. -/
def Canonical (rows : List Raw) (keys : RiskWire.Keys) :=
  ∀ price, RiskWire.lookup rows keys.risk = some price → price.data.length = 243 → byte price 242 ≤ 1

theorem decision (h : Site s ctx ip rows older e a keys) (canonical : Canonical rows keys) :
    (∃ t f st price, Selected s t ctx ip rows older e a keys f st price) ∨
    Denied s ctx ip e a rows := by
  cases state : RiskWire.lookup rows keys.state with
  | none => exact Or.inr (LaneCashMissing.state h state)
  | some st =>
    by_cases sl : st.data.length = 51
    · obtain ⟨acc,u,first⟩ := CollectState.fetch h.view h.answers (Nat.le_trans (by decide) h.room)
        h.id state sl
      by_cases valid : Valid e st keys.market
      · cases risk : RiskWire.lookup rows keys.risk with
        | none => exact Or.inr (LaneCashMissing.riskAbsent h first valid risk)
        | some price =>
          obtain ⟨f,t,found⟩ := CollectRiskFind.locateBoth h.view h.room first valid risk
          by_cases rl : price.data.length = 243
          · have im := LaneCashSite.selection h found sl rl
            have records : LaneCashInspect.Records s t ctx ip rows older e a keys f st price :=
              ⟨h,state,risk,valid,found,im⟩
            rcases LaneCashInspect.decideRow records (canonical price risk rl) with yes|no
            · exact Or.inl ⟨t,f,st,price,yes⟩
            · exact Or.inr no
          · exact Or.inr (LaneCashWidths.riskSize h state risk found rl)
      · exact Or.inr (LaneCashMissing.invalid h state first valid)
    · exact Or.inr (LaneCashWidths.state h state sl)

end Program.LaneCashSnapshot
