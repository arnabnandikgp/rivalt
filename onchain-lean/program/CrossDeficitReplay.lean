import CrossDeficitSigned
import DefaultRecoveryBinding

namespace Program.CrossDeficitReplay
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitWire (slots)
open CrossDeficitAdmission (audit)
open CrossDeficitValidate (suffix)
open CrossDeficitBegin (Initial)
open CrossDeficitPlan (Track attempt output rewrite)
open CrossDeficitDecision (approved trace)
open CrossDeficitWritten (Written)
open CrossDeficitAttest (Matches)
open BankWire (message)
open GovernInput (Frame)
open GovernProof (Success)
variable {s t : SvmState} {p len : Ptr} {ds : List SerializedAccSpec} {a : Track}
    {all out : List Row} {events : List Bytes}

open CrossDeficitPlan (step sequence scan first next fresh revision session)
open CrossDeficitBank (Bank)
open CrossDeficitScope (growth preserved covered restricted newOnly heldRevision honest)

open DefaultPendingSlices (slice)
open DefaultRecoveryBinding (advanced)

theorem countBound {z : Track} (success : scan a xs = (z,true))
    (cap : a.markets.length ≤ 16) :
    z.markets.length ≤ 16 ∧
    z.markets.length + a.additions.length = a.markets.length + z.additions.length := by
  induction xs generalizing a with
  | nil =>
    rw [scan] at success
    cases success
    exact ⟨cap,rfl⟩
  | cons x xs ih =>
    rw [scan] at success
    split at success
    · rename_i ok
      have one : (next a x).markets.length ≤ 16 ∧
          (next a x).markets.length + a.additions.length =
            a.markets.length + (next a x).additions.length := by
        by_cases added : fresh a x
        · have := (ok.2.2 added).2
          simp only [next,ite_eq_left added,CrossDeficitHolds.length,List.length_append,
            List.length_singleton]
          omega
        · rw [next,ite_eq_right added]
          exact ⟨cap,rfl⟩
      obtain ⟨sz,eq⟩ := ih success one.1
      exact ⟨sz,by have := one.2;omega⟩
    · cases success

theorem countAfter (ok : approved rt slot ix b rest xs a) :
    a.markets.length ≤ 16 ∧ a.markets.length = prior b + a.additions.length ∧
    0 < a.additions.length ∧ (trace b xs a).length = a.additions.length + 1 := by
  obtain ⟨cap,eq⟩ := countBound ok.2.1 (by
    rw [first,CrossDeficitScope.priorCount];exact ok.1.2.2.2.2.2.2)
  have grown := ok.2.2.1.1
  simp only [first,List.length_nil,Nat.add_zero,CrossDeficitScope.priorCount] at eq
  exact ⟨cap,eq,by omega,by simp [trace]⟩

structure Counters (b : Bundle) (a : Track) : Prop where
  sessionStep : (word (output b a).s.raw 90).toNat = step b
  marginSequence : (word (output b a).ma.raw 101).toNat = sequence b
  count : prior (output b a) = a.markets.length
  collateral : (output b a).ma.raw.data.take 101 = b.ma.raw.data.take 101
  positions : (output b a).ma.raw.data.drop 109 = b.ma.raw.data.drop 109

theorem updated (ok : approved rt slot ix b rest xs a) : Counters b a := by
  have sz := (countAfter ok).1
  have w := CrossDeficitFields.width ok.1.1.2.2.1
  have m := w.ma
  have q := w.sess
  obtain ⟨_,_,lim,fit⟩ := ok.2.2.1
  have low : (b.ma.raw.data.take 101).length = 101 := by simp;omega
  have ss : (b.s.raw.data.take 90).length = 90 := by simp;omega
  refine ⟨advanced ?_ lim,advanced ?_ fit,?_,?_,?_⟩
  · refine slice (b.s.raw.data.take 90)
      ([0] ++ encode 4 a.markets.length ++ a.markets.flatMap (encode 4) ++
        b.s.raw.data.drop (103+4*a.markets.length)) ss (width ..) ?_
    simp only [output,session,List.append_assoc]
  · exact slice _ (b.ma.raw.data.drop 109) low (width ..) rfl
  · have part : field (output b a).s.raw 99 4 = encode 4 a.markets.length := by
      refine slice (b.s.raw.data.take 90 ++ encode 8 (step b) ++ [0])
        (a.markets.flatMap (encode 4) ++ b.s.raw.data.drop (103+4*a.markets.length))
        (by rw [List.length_append,List.length_append,ss,width];rfl) (width ..) ?_
      simp only [output,session,List.append_assoc]
    exact (congrArg Wire.decode part).trans (roundTrip 4 _ (by omega))
  · simp only [output,revision,List.append_assoc,List.take_left' low]
  · have prefixLen : (b.ma.raw.data.take 101 ++ encode 8 (sequence b)).length = 109 := by
      rw [List.length_append,low,width]
    exact List.drop_left' prefixLen

/-- The very same instruction bytes cannot be applied again after a successful
step, even if the remaining witnesses or clock are replaced. -/
theorem once (ok : approved rt slot ix b rest xs a) (rt' : Runtime) (slot' : Ptr)
    (tail : List Row) : (attempt rt' slot' ix (rows (output b a) tail)).1 = none := by
  apply CrossDeficitDecision.refused.mpr
  rintro ⟨ys,z,again⟩
  have orig := ok.1.1.2.2.2.2.2.1.1
  have later := again.1.1.2.2.2.2.2.1.1
  rw [(updated ok).sessionStep,step,orig] at later
  omega

end Program.CrossDeficitReplay
