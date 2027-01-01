import DefaultRecoveryCheck
import AdlPermitWitnessed

namespace Program.DefaultRecoverySpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open AdlPermitWitnessed (Ready Exact)
open BankTable (descriptor member)
open StartInput (Input)

structure Layout (q : Slots) (b : Bundle) : Prop where
  guardian : (keyPtr q.g).toNat+32 ≤ (dataPtr q.risk).toNat
  caseKey : (dataPtr q.risk).toNat+b.risk.raw.data.length ≤ (keyPtr q.e).toNat
  body : (keyPtr q.e).toNat+32 ≤ (dataPtr q.e).toNat

theorem layout (h : Input s p len xs rt (rows b rest)) (diff : distinct b) :
    Layout (slots p xs len) b := by
  have many := DefaultRecoveryInput.many h
  have orig := DefaultRecoveryInput.splitSlots h ((DefaultRecoveryInput.canonical h).mpr diff)
  have slot (i : Nat) (lt : i < 11) :=
    BankFundSpace.slot h.bank (i:=i) (by omega) (orig i lt)
  have first := slot 0 (by decide)
  have risk := slot 5 (by decide)
  have evidence := slot 6 (by decide)
  have mb := BankSpan.bounds h.bank.wire (member (i:=5) (by omega)) (orig 5 (by decide))
  have left := BankFundSpace.monotone h.bank (i:=1) (j:=5) (by decide) (by omega)
  have width : b.risk.raw.data.length = (descriptor xs 5).dataLen.toNat := by
    have eq : (rows b rest)[5]? = some b.risk := rfl
    rw [Option.some.inj (eq.symm.trans (h.original 5 (by omega) (orig 5 (by decide))))]
    exact BankTable.size
  have pad : (accPtr p xs 0).toNat+88+10240 ≤ (accPtr p xs 1).toNat := first.pad
  have g := first.key
  have d := risk.data
  have a := evidence.data
  have e := evidence.key
  have limit : (dataPtr (accPtr p xs 5)).toNat + (descriptor xs 5).dataLen.toNat ≤
      (accPtr p xs 6).toNat := mb.limit
  constructor
  · change (keyPtr (accPtr p xs 0)).toNat+32 ≤ (dataPtr (accPtr p xs 5)).toNat
    omega
  · change (dataPtr (accPtr p xs 5)).toNat+b.risk.raw.data.length ≤ (keyPtr (accPtr p xs 6)).toNat
    omega
  · change (keyPtr (accPtr p xs 6)).toNat+32 ≤ (dataPtr (accPtr p xs 6)).toNat
    omega

theorem above (h : Input s p len xs rt (rows b rest)) :
    s.stackSp.toNat ≤ (accPtr p xs 11).toNat := by
  have m := DefaultRecoveryInput.many h
  have lo := (BankFundSpace.slot h.bank (i:=0) (by omega) (StartInput.first (a:=b.g) (b:=b.d) (d:=b.m) (sys:=b.st) (rest:=b.role::b.risk::b.e::b.ma::b.ip::b.l::b.r::rest) h)).low
  exact Nat.le_trans (Nat.le_trans h.bank.low lo) (BankFundSpace.monotone h.bank (by decide) m)

theorem ready (h : Input s p len xs rt (rows b rest)) (diff : distinct b) :
    Ready s (slots p xs len).pid (slots p xs len).first rt rest := by
  have im := DefaultRecoveryInput.images h ((DefaultRecoveryInput.canonical h).mpr diff)
  have hi := above h
  refine ⟨hi,?_⟩
  rintro r rfl marker
  have idx : 11 < xs.length := by rw [←h.count];exact Nat.lt_succ_self _
  have orig := BankDescriptor.original h.bank idx (BankObserved.initial s) marker
  have descr := BankFundSpace.slot h.bank idx orig
  have data := descr.data
  have bound := (dataPtr (accPtr p xs 11)).toNat_lt
  have exactRow : (rows b [r])[11]? = some r := rfl
  have f : Slot s (accPtr p xs 11) r.raw r.funds := by
    rw [Option.some.inj (exactRow.symm.trans (h.original 11 idx orig))]
    exact (BankSlot.setup h.bank.wire h.bank.low (member idx) orig).1
  have pos : (accPtr p xs 11+ABI.accIsExecutableOffset).toNat = (accPtr p xs 11).toNat+3 :=
    u64_add_ofNat_toNat_noWrap (k:=3) (by omega)
  refine ⟨AdlPermitHeader.view h.bank.low f,im.program,?_,f.executable⟩
  change _ ≤ (accPtr p xs 11+ABI.accIsExecutableOffset).toNat
  omega

theorem disjoint (h : Input s p len xs rt (rows b rest)) (diff : distinct b)
    (small : rest.length ≤ 1) :
    Exact s (slots p xs len).first rest ↔ ((rows b rest).map (·.raw.account.key)).Nodup := by
  cases rest with
  | nil => exact iff_of_true (.inl rfl) diff
  | cons r tail =>
    have eq : tail = [] := by simpa using small
    subst tail
    have idx : 11 < xs.length := by rw [←h.count];exact Nat.lt_succ_self _
    have marker : s.mem (accPtr p xs 11) = ABI.nonDupMarker ↔ (descriptor xs 11).isDup = false := by
      refine ⟨BankDescriptor.original h.bank idx (BankObserved.initial s),fun orig => ?_⟩
      have mark := BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
      rw [BankWithdrawalCursor.marker,ite_eq_right (by simp [orig])] at mark
      exact mark
    rw [Exact,or_iff_right (by simp),show (slots p xs len).first = accPtr p xs 11 by rfl,
      marker,MarketReservesInput.fresh h idx]
    change r.raw.account.key ∉ (rows b []).map (·.raw.account.key) ↔
      (((rows b []) ++ [r]).map (·.raw.account.key)).Nodup
    rw [List.map_append,List.nodup_append]
    unfold distinct at diff
    simp [diff]

end Program.DefaultRecoverySpace
