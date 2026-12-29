import BankFundInspect

namespace Program.BankFundRequired
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope ObserveFundRoute
variable {num : Ptr}

abbrev args (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Observation.arguments (message s p xs len)

structure Body (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  count : xs.length = 9
  parents : Prefix xs id
  risk : Field xs 5 243 id
  fund : (descriptor xs 6).isDup = false
  acc : (descriptor xs 7).isDup = false
  system : (descriptor xs 8).isDup = false
  first : (descriptor xs 6).lamports = 0
  second : (descriptor xs 7).lamports = 0

theorem original {id : Pubkey} (body : Body xs id) : BankOriginal.Unique xs := by
  intro i idx
  have := body.count
  have scope : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 := by omega
  rcases scope with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact body.parents.1.first
  · exact body.parents.1.config.original
  · exact body.parents.1.domain.original
  · exact body.parents.2.market.original
  · exact body.parents.2.state.original
  · exact body.risk.original
  · exact body.fund
  · exact body.acc
  · exact body.system

structure Calls (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Prop where
  first : ∀ t w b, auth (slots p xs len) s = .ok () t →
    openAt t w p xs len false b → Invoked t w p xs false
  second : ∀ t u w b, auth (slots p xs len) s = .ok () t → create p xs len false t = .ok () u →
    openAt u w p xs len true b → Invoked u w p xs true

theorem wide (form : ObserveTerms.Form (args s p xs len) num) : 33+4*num ≤ len := by
  have size := form.size
  have hi : (args s p xs len).length ≤ len.toNat := by
    have full : (message s p xs len).length = len.toNat := BankWire.length ..
    unfold args Observation.arguments
    split
    · rw [List.length_take];omega
    split
    · rw [List.length_take];omega
    exact Nat.le_of_eq full
  rw [UInt64.le_iff_toNat_le,UInt64.toNat_add,UInt64.toNat_mul,
    show (4:Ptr).toNat = 4 by rfl,show (33:Ptr).toNat = 33 by rfl]
  omega

variable (h : BankObserved.Input s p xs len)
    (sel : (message s p xs len).take 8 = fundTag)
include h sel

theorem input : BytesAt s (OwnerPair.message p xs) (args s p xs len) := by
  have bytes := (BankLayout.instruction h.wire h.low).2.1
  simp only [args,Observation.arguments,sel,fundTag]
  exact BankWirePair.take bytes _

theorem required (room : 336 ≤ s.stackSp.toNat) (calls : Calls s p xs len)
    (ok : ObserveSetup.entry p s = .ok () t) :
    Body xs (receiver s p xs len) ∧ ∃ num, ObserveTerms.Form (args s p xs len) num := by
  obtain ⟨count,num,fits,form⟩ := BankSetupGuard.fundingPrefix h sel ok
  rw [ObserveFundRoute.route h.wire fits count form (input h sel),ObserveFundRoute.run] at ok
  obtain ⟨a,u,v,yes,⟨w,first,second⟩,snap,_⟩ := ok
  obtain ⟨pre,f⟩ := BankSetupTable.checked (code := 6007) h (by omega) room yes
  obtain ⟨_,start,_⟩ := BankFundScope.parts (acc := false) first
  obtain ⟨_,dst,sys,zero,_⟩ := BankSetupFresh.required (i := 6) (j := 8)
    h f (by omega) (by omega) (by omega) start
  have one := BankFundPlace.complete h count pre (acc := false) dst
    (fun b y => calls.first a y b yes) first
  obtain ⟨last,empty⟩ := BankFundInspect.accumulator h count pre f dst one second
  have two := BankFundPlace.complete h count pre (acc := true) last
    (fun b y => calls.second a w y b yes first) second
  have risk := BankFundInspect.snapshot h count pre f dst one last two snap
  exact ⟨⟨count,pre,risk,dst,last,sys,zero,empty⟩,num,form⟩

theorem alias (room : 336 ≤ s.stackSp.toNat) (calls : Calls s p xs len)
    (canonical : BankAlias.Canonical xs keys) (idx : i < xs.length) (le : j < i) (eq : keys j = keys i) :
    ∃ code v, ObserveSetup.entry p s = .err code v ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  have orig := original (required h sel room calls ok).1 i idx
  have dup := (canonical.repeated i idx).mpr ⟨j,le,eq⟩
  rw [orig] at dup
  contradiction

end Program.BankFundRequired
