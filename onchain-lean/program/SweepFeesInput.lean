import SweepFeesInit
import SweepFeesFour
import SweepFeesAlias
import TopUpInsuranceInput

namespace Program.SweepFeesInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)
open SweepFeesInit (Images identify)
open SweepFeesWire (witnesses init)
variable {i j m : Nat} {r : Row}

abbrev Originals (xs : List SerializedAccSpec) (n : Nat) :=
  ∀ i, i < n → (descriptor xs i).isDup = false

variable (h : Input s p len xs rt b.list)
include h

theorem count : xs.length = 15 := h.count.symm

theorem initial (ok : identify (slots p len xs) s = .ok () t) : Originals xs 11 := by
  have size := count h
  obtain ⟨v0,v1,v2,v3,v4,v5,v6,v7,v8,v9,v10⟩ := SweepFeesInit.markers ok
  intro i lt
  apply BankDescriptor.original h.bank (by omega) (BankObserved.initial s)
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 by omega)
      with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact v0
  · exact v1
  · exact v2
  · exact v3
  · exact v4
  · exact v5
  · exact v6
  · exact v7
  · exact v8
  · exact v9
  · exact v10

theorem original (orig : Originals xs 11) (fr : Frame s t 808)
    (ok : witnesses (slots p len xs) t = .ok () u) : distinct b = true := by
  have size := count h
  obtain ⟨c0,c1,c2,c3⟩ := SweepFeesFour.markers ok
  apply (SweepFeesAlias.distinct h).mpr
  intro i lt
  by_cases small : i < 11
  · exact orig i small
  apply BankDescriptor.original h.bank (by omega) fr
  rcases (show i = 11 ∨ i = 12 ∨ i = 13 ∨ i = 14 by omega) with rfl|rfl|rfl|rfl
  · exact c0
  · exact c1
  · exact c2
  · exact c3

theorem slot (hi : i < 15) (orig : (descriptor xs i).isDup = false)
    (eq : b.list[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have idx : i < xs.length := by rw [count h];exact hi
  rw [Option.some.inj (eq.symm.trans (h.original i idx orig))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (member idx) orig).1,BankTable.size⟩

theorem images (o : Originals xs 11) : Images s (slots p len xs) rt b := by
  have account (i : Nat) (r : Row) (lt : i < 11) (eq : b.list[i]? = some r) :=
    (slot h (i:=i) (by omega) (o i lt) eq).1
  exact ⟨⟨h.bank.low,by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    account 0 b.d (by decide) rfl,account 1 b.m (by decide) rfl,account 2 b.i (by decide) rfl⟩,
    ⟨account 3 b.mint (by decide) rfl,account 5 b.v (by decide) rfl,
      account 8 b.w (by decide) rfl,account 10 b.tok (by decide) rfl⟩,
    account 4 b.a (by decide) rfl,account 6 b.l (by decide) rfl,account 7 b.x (by decide) rfl,
    account 9 b.f (by decide) rfl⟩

theorem later (f : Frame s t m) (hi : i < 15) (orig : (descriptor xs i).isDup = false)
    (eq : b.list[i]? = some r) : Slot t (accPtr p xs i) r.raw r.funds := by
  have im := (slot h hi orig eq).1
  have ix : i < xs.length := by rw [count h];exact hi
  let a := accPtr p xs i
  have span := BankFundSpace.slot h.bank ix orig
  have room : a.toNat + 88 + 10240 ≤ (accPtr p xs (i+1)).toNat := span.pad
  have cap := (accPtr p xs (i+1)).toNat_lt
  have high : s.stackSp.toNat ≤ a.toNat := im.info.above
  have le : t.stackSp.toNat ≤ s.stackSp.toNat := by have := f.level;omega
  have keep (j : Nat) (lt : j < 88) :
      t.readU8 (a+UInt64.ofNat j) = s.readU8 (a+UInt64.ofNat j) := by
    have off : (a+UInt64.ofNat j).toNat = a.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    exact f.keep _ (by omega)
  have funds : (a+ABI.accLamportsOffset).toNat = a.toNat+72 := span.funds
  have cash : t.readU64 (a+ABI.accLamportsOffset) = s.readU64 (a+ABI.accLamportsOffset) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun _ lo _ => f.keep _ (by omega))
  exact ⟨OwnerAdmission.metaAfter im.info (GovernInput.below f) le,
    OwnerScratch.keepInput im.data (Nat.le_trans h.bank.low im.high) (GovernInput.below f),im.high,
    by rw [show t.readU8 (a+ABI.accIsSignerOffset) = s.readU8 (a+ABI.accIsSignerOffset)
      from keep 1 (by decide)];exact im.signer,
    by rw [SvmState.readU8,f.keep _ im.flag];exact im.writable,
    by rw [show t.readU8 (a+ABI.accIsExecutableOffset) = s.readU8 (a+ABI.accIsExecutableOffset)
      from keep 3 (by decide)];exact im.executable,
    cash.trans im.balance,Nat.le_trans le im.flag⟩

theorem four (diff : distinct b = true) (fr : Frame s t 808) :
    SweepFeesFour.Images t (slots p len xs) rt b := by
  have orig := (SweepFeesAlias.distinct h).mp diff
  have im := images h (fun i lt => orig i (by omega))
  have le := fr.level
  have low := h.bank.low
  exact ⟨by omega,keyAfter im.parents.program fr,keyAfter im.parents.market.info.address fr,
    SweepFeesAlias.nodup diff,
    later h (r:=b.c0) (i:=11) fr (by decide) (orig _ (by decide)) rfl,
    later h (r:=b.c1) (i:=12) fr (by decide) (orig _ (by decide)) rfl,
    later h (r:=b.c2) (i:=13) fr (by decide) (orig _ (by decide)) rfl,
    later h (r:=b.c3) (i:=14) fr (by decide) (orig _ (by decide)) rfl⟩

end Program.SweepFeesInput
