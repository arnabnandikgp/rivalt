import CrossDeficitParents
import CrossDeficitRemaining
import MarketReservesInput
import BackstopReleaseOriginal

namespace Program.CrossDeficitInput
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
open BankSlot (Slot)
open CollectSequence (bind)
open AdlPermitHeader (view)
open CrossDeficitWire (Slots)
variable {s t u : SvmState} {p len : Ptr} {q : Slots}
open JournalOpenSpace (Parent)
open GovernInput (Frame)
open CrossDeficitHeader (Images)
open CrossDeficitSeeds CrossDeficitFields
open GovernLookup (domainResult)
open GovernCheck (Spec combine asSpec)
open CrossDeficitWire (slots)
open BankTable (descriptor member)
open StartInput (Input)
open MarketReservesInput (Fresh fresh)
variable {ds : List SerializedAccSpec}

abbrev original (s : SvmState) (q : Slots) :=
  s.mem q.margin = ABI.nonDupMarker ∧ s.mem q.session = ABI.nonDupMarker

abbrev separate (b : Bundle) :=
  ([b.d,b.ma,b.s].map (·.raw.account.key)).Nodup

abbrev headers (q : Slots) :=
  CrossDeficitAccounts.headers q.domain q.margin q.session q.pid

theorem required (ok : headers q s = .ok () t) : original s q := by
  simp only [headers,CrossDeficitAccounts.headers,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff] at ok
  obtain ⟨_,⟨a,rfl⟩,_,⟨b,_⟩,_⟩ := ok
  exact ⟨a,b⟩

variable (h : Input s p len ds rt (rows b rest))
include h

theorem countEq : 3 + rest.length = ds.length := by
  have := h.count
  simp only [rows,List.length_cons] at this
  omega

theorem distinct : BankOriginal.Unique ds ↔ ((rows b rest).map (·.raw.account.key)).Nodup :=
  BackstopReleaseOriginal.unique h

theorem many : 3 ≤ ds.length := by rw [←countEq h];omega

theorem marked {i : Nat} (hi : i < 3) :
    s.mem (accPtr p ds i) = ABI.nonDupMarker ↔ (descriptor ds i).isDup = false := by
  have idx := Nat.lt_of_lt_of_le hi (many h)
  refine ⟨BankDescriptor.original h.bank idx (BankObserved.initial s),fun orig => ?_⟩
  have mark := BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
  rw [BankWithdrawalCursor.marker,ite_eq_right (by simp [orig])] at mark
  exact mark

theorem canonical : original s (slots p ds len) ↔ separate b := by
  have point (i : Nat) (hi : i < 3) :=
    (marked h hi).trans (fresh h (Nat.lt_of_lt_of_le hi (many h)))
  change s.mem (accPtr p ds 1) = ABI.nonDupMarker ∧
    s.mem (accPtr p ds 2) = ABI.nonDupMarker ↔ _
  rw [point 1 (by decide),point 2 (by decide)]
  simp only [separate,Fresh,rows,OrderInput.name,List.nodup_cons,List.nodup_nil,
    List.map_cons,List.map_nil,List.mem_cons,List.not_mem_nil,List.take_succ_cons,List.take_zero,
    List.getElem?_cons_succ,List.getElem?_cons_zero,Option.map_some,Option.getD_some]
  grind only

theorem splitSlots (ok : separate b) :
    ∀ i, i < 3 → (descriptor ds i).isDup = false := by
  have m := many h
  obtain ⟨ma,sess⟩ := (canonical h).mpr ok
  intro i hi
  rcases show i = 0 ∨ i = 1 ∨ i = 2 by omega with rfl|rfl|rfl
  · rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated 0 (by omega)]
    rintro ⟨_,lt,_⟩
    omega
  · exact (marked h (i:=1) (by decide)).mp ma
  · exact (marked h (i:=2) (by decide)).mp sess

theorem image (ok : separate b) :
    Images s (slots p ds len) rt b ∧ Data s (slots p ds len) b ∧
    (dataPtr (accPtr p ds 2)).toNat+b.s.raw.data.length < 2^64 := by
  have orig := splitSlots h ok
  have atSlot (i : Nat) (hi : i < 3) (r : Row) (eq : (rows b rest)[i]? = some r) :
      Slot s (accPtr p ds i) r.raw r.funds ∧
      (dataPtr (accPtr p ds i)).toNat+r.raw.data.length < 2^64 := by
    have idx := Nat.lt_of_lt_of_le hi (many h)
    rw [Option.some.inj (eq.symm.trans (h.original i idx (orig i hi)))]
    obtain ⟨slot,limit⟩ := BankSlot.setup h.bank.wire h.bank.low (member idx) (orig i hi)
    exact ⟨slot,Nat.lt_of_le_of_lt (by rw [BankTable.size];exact limit) (OwnerPair.message p ds).toNat_lt⟩
  have dom := atSlot 0 (by decide) b.d rfl
  have ma := atSlot 1 (by decide) b.ma rfl
  have sess := atSlot 2 (by decide) b.s rfl
  have im : Images s (slots p ds len) rt b :=
    ⟨h.bank.low,by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
      dom.1,ma.1,sess.1⟩
  exact ⟨im,data im ma.2,sess.2⟩

theorem accepted : headers (slots p ds len) s = .ok () t ↔
    (separate b ∧ header rt b) ∧ t = s := by
  constructor
  · intro op
    have ok := (canonical h).mp (required op)
    obtain ⟨hdr,e⟩ := (CrossDeficitHeader.accepted (image h ok).1).mp op
    exact ⟨⟨ok,hdr⟩,e⟩
  · rintro ⟨⟨ok,hdr⟩,e⟩
    exact (CrossDeficitHeader.accepted (image h ok).1).mpr ⟨hdr,e⟩

end Program.CrossDeficitInput
