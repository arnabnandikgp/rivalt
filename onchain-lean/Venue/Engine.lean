import Venue.Activation
import Venue.GovernArgs
import Venue.Release
import Venue.FundingWire
import Venue.OwnerFault
import Venue.OwnerBook

/-! One entry for the financial engine. Dispatch uses the signed bytes alone.
The decoded account list and all host responses enter after selection. -/
namespace Venue.Engine
open CashAccounts CashEntry CashWire Governance Wire

inductive Family where
  | cash | owner | governance | creation | registry | activation | observation | epoch | release
  deriving DecidableEq

structure Entry where
  tag : Bytes
  name : String
  family : Family

def table : List Entry :=
  [
    ⟨[170,194,140,123,123,228,130,24],"activate_local_market",.activation⟩,
    ⟨[116,223,191,72,63,82,23,90],"attach_cross_market",.owner⟩,
    ⟨[235,101,189,179,81,132,201,101],"close_empty_margin",.owner⟩,
    ⟨[59,143,135,241,48,167,78,170],"close_isolated_position",.owner⟩,
    ⟨[235,252,189,200,118,201,5,252],"configure_market",.governance⟩,
    ⟨[1,83,85,71,13,123,34,84],"configure_risk_layout",.creation⟩,
    ⟨[200,131,91,231,9,201,110,148],"create_isolated_position",.creation⟩,
    ⟨[19,155,72,104,164,192,3,68],"create_margin",.creation⟩,
    ⟨[242,35,198,137,82,225,242,182],"deposit",.cash⟩,
    ⟨[129,81,184,191,58,224,149,90],"finalize_funding",.epoch⟩,
    ⟨[218,234,128,15,82,33,236,253],"grant_role",.creation⟩,
    ⟨[124,183,101,247,63,234,219,165],"initialize_domain",.creation⟩,
    ⟨[242,17,236,72,101,254,45,232],"initialize_funding",.observation⟩,
    ⟨[57,4,168,117,28,100,123,236],"initialize_local_risk",.observation⟩,
    ⟨[188,233,252,106,134,146,202,91],"initialize_protocol",.creation⟩,
    ⟨[62,83,162,51,66,75,126,213],"initialize_signing_domain",.creation⟩,
    ⟨[161,93,3,53,190,113,67,32],"list_market",.creation⟩,
    ⟨[32,128,119,131,82,186,232,187],"move_isolated_cash",.owner⟩,
    ⟨[231,1,228,224,229,212,172,2],"prepare_cross_record",.registry⟩,
    ⟨[54,176,45,16,14,53,132,255],"prepare_directory_child",.registry⟩,
    ⟨[245,184,120,68,48,199,119,65],"prepare_directory_root",.registry⟩,
    ⟨[79,3,230,252,157,180,157,189],"prepare_position_record",.registry⟩,
    ⟨[20,97,74,161,90,250,122,198],"prepare_tick_page",.registry⟩,
    ⟨[194,23,98,4,101,232,40,3],"prepare_trader_residual",.registry⟩,
    ⟨[22,153,241,216,30,226,147,204],"refresh_funding_mark",.observation⟩,
    ⟨[96,255,218,190,227,253,105,8],"refresh_risk_snapshot",.observation⟩,
    ⟨[249,107,76,14,37,168,161,101],"release_position_cash",.release⟩,
    ⟨[82,251,31,123,11,149,198,159],"revise_market_maintenance",.governance⟩,
    ⟨[200,146,177,112,25,101,75,45],"sample_premium",.epoch⟩,
    ⟨[242,30,46,76,108,235,128,181],"set_delegate",.owner⟩,
    ⟨[101,175,83,107,200,141,155,182],"set_market_status",.governance⟩,
    ⟨[165,37,22,127,153,115,111,40],"transfer_internal_cash",.owner⟩,
    ⟨[36,223,162,98,168,209,75,151],"update_role",.governance⟩,
    ⟨[183,18,70,156,148,109,161,34],"withdraw",.cash⟩ ]

def lookup (ix : Bytes) := table.find? (fun e => e.tag == ix.take 8)

set_option maxRecDepth 4096 in
set_option maxHeartbeats 1200000 in
theorem inventory :
    table.length = 34 ∧ (table.map Entry.tag).Nodup ∧ (table.map Entry.name).Nodup ∧
    (table.all (fun e => e.tag.length == 8)) = true := by decide

theorem find (rows : List Entry) (ix : Bytes) (x : Entry) (h : (rows.map Entry.tag).Nodup)
    (mem : x ∈ rows) (tag : x.tag = ix.take 8) :
    rows.find? (fun e => e.tag == ix.take 8) = some x := by
  induction rows with
  | nil => contradiction
  | cons a rows ih =>
    rw [List.map_cons,List.nodup_cons] at h
    rcases List.mem_cons.mp mem with rfl|mem
    · simp [tag]
    · have different : a.tag ≠ ix.take 8 := by
        intro same
        exact h.1 (List.mem_map.mpr ⟨x,mem,tag.trans same.symm⟩)
      simp [different,ih h.2 mem]

theorem selected (ix : Bytes) (x : Entry) :
    lookup ix = some x ↔ x ∈ table ∧ x.tag = ix.take 8 := by
  constructor
  · intro h
    unfold lookup at h
    have eq := List.find?_some h
    exact ⟨List.mem_of_find?_eq_some h,beq_iff_eq.mp eq⟩
  · exact fun h => find _ _ _ inventory.2.1 h.1 h.2

theorem short {ix : Bytes} (h : ix.length < 8) : lookup ix = none := by
  rw [lookup,List.find?_eq_none]
  intro row mem eq
  have hw := List.all_eq_true.mp inventory.2.2.2 row mem
  rw [beq_iff_eq.mp eq] at hw
  simp [List.take_of_length_le (Nat.le_of_lt h)] at hw
  omega

structure Inputs where
  env : Env
  directory : RiskWire.Directory
  host : Balances → Call → Response
  oracle : Key
  feed : Derive
  digest : Registry.Digest

structure Report where
  accepted : Bool
  post : List Raw
  events : List Bytes
  transfer : Option Call

def stop (xs : List Raw) : Report := ⟨false,xs,[],none⟩

def finish (xs : List Raw) : Option (List Raw × List Bytes) → Report
  | none => stop xs
  | some (post,events) => ⟨true,post,events,none⟩

def run (f : Family) (i : Inputs) (ix : Bytes) (xs : List Raw) : Report :=
  let e := i.env
  match f with
  | .cash =>
    let r := Cross.dispatch e.runtime i.directory e.clock (ix.take 16) xs i.host
    ⟨!r.events.isEmpty,r.post,r.events,r.call⟩
  | .owner =>
    let (ok,post,events) := OwnerContract.receipt e.runtime e.clock ix xs
    ⟨ok,post,events,none⟩
  | .governance => finish xs (Governance.dispatch e (GovernArgs.arguments ix) xs)
  | .creation => finish xs ((Creation.dispatch e (Creation.arguments ix) xs).map fun post => (post,[]))
  | .registry => finish xs (Registry.dispatch e i.digest (Registry.arguments ix) xs)
  | .activation => finish xs (Activation.dispatch e ix xs)
  | .observation => finish xs (Observation.dispatch e i.oracle i.feed (Observation.arguments ix) xs)
  | .epoch => finish xs (FundingWire.dispatch e (FundingWire.arguments ix) xs)
  | .release => finish xs (Release.dispatch e (ix.take 16) xs)

def dispatch (i : Inputs) (ix : Bytes) (xs : List Raw) : Report :=
  match lookup ix with
  | none => stop xs
  | some op => run op.family i ix xs

theorem exclusive (i : Inputs) (ix : Bytes) (xs : List Raw) {op : Entry}
    (mem : op ∈ table) (h : op.tag = ix.take 8) :
    dispatch i ix xs = run op.family i ix xs := by
  rw [dispatch,(selected ix op).mpr ⟨mem,h⟩]

theorem unknown (i : Inputs) (ix : Bytes) (xs : List Raw)
    (absent : ∀ x ∈ table, x.tag ≠ ix.take 8) : dispatch i ix xs = stop xs := by
  have h : lookup ix = none := by
    simp only [lookup,List.find?_eq_none,beq_iff_eq]
    exact absent
  rw [dispatch,h]

theorem noneCommitted (xs : List Raw) (out : Option (List Raw × List Bytes))
    (h : (finish xs out).accepted = false) : finish xs out = stop xs := by
  cases out <;> simp_all [finish]

theorem refusal (i : Inputs) (ix : Bytes) (xs : List Raw) (f : Family)
    (h : (run f i ix xs).accepted = false) :
    (run f i ix xs).post = xs ∧ (run f i ix xs).events = [] := by
  cases f with
  | cash =>
    simp only [run,Bool.not_eq_false',List.isEmpty_iff] at h
    exact ⟨Cross.noPartialCommit _ _ _ _ _ _ h,h⟩
  | owner =>
    simp only [run,OwnerContract.receipt] at h ⊢
    cases he : Membership.dispatch i.env.runtime i.env.clock ix xs <;> simp_all
  | _ =>
    simp only [run] at h ⊢
    rw [noneCommitted _ _ h]
    exact ⟨rfl,rfl⟩

theorem rollback (i : Inputs) (ix : Bytes) (xs : List Raw) (h : (dispatch i ix xs).accepted = false) :
    (dispatch i ix xs).post = xs ∧ (dispatch i ix xs).events = [] := by
  unfold dispatch at *
  split
  · exact ⟨rfl,rfl⟩
  · next op ok =>
    rw [ok] at h
    exact refusal i ix xs op.family h

theorem ownerCommit {i : Inputs} {ix : Bytes} {xs : List Raw} {op : Entry}
    (found : lookup ix = some op) (family : op.family = .owner)
    (order : ∀ o m a, xs = [o,m,a] → (Membership.slots m).Pairwise Membership.before)
    (ok : (dispatch i ix xs).accepted = true) :
    let z := dispatch i ix xs
    OwnerContract.Contract i.env.runtime i.env.clock ix xs (z.post,z.events) ∧
      OwnerBook.Preserved xs z.post ∧ z.transfer = none := by
  simp only [dispatch,found,run,family,OwnerContract.receipt] at ok ⊢
  cases h : Membership.dispatch i.env.runtime i.env.clock ix xs with
  | none => simp [h] at ok
  | some result =>
    obtain ⟨post,events⟩ := result
    exact ⟨(OwnerContract.dispatch_iff _ _ _ _ _).mp h,OwnerBook.conserved order h,trivial⟩

theorem transferScope {i : Inputs} {ix : Bytes} {xs : List Raw}
    (h : (dispatch i ix xs).transfer ≠ none) :
    ∃ op ∈ table, op.tag = ix.take 8 ∧ op.family = .cash := by
  cases found : lookup ix with
  | none => simp [dispatch,found,stop] at h
  | some op =>
    obtain ⟨mem,tag⟩ := (selected ix op).mp found
    refine ⟨op,mem,tag,?_⟩
    simp only [dispatch,found] at h
    have empty (out : Option (List Raw × List Bytes)) : (finish xs out).transfer = none := by
      cases out <;> rfl
    cases family : op.family <;> simp [family,run,empty] at h ⊢

end Venue.Engine
