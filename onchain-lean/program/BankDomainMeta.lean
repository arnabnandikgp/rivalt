import BankDomainStage

namespace Program.BankDomainMeta
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateDomainFlow (Slots Trace dom vault ledger total)
open CreateDomainRoute (root)
open CreateDomainLookup (buf domArgs authArgs vaultArgs cashArgs)
open CreateDomainHost
variable {v w z post : SvmState} {db ab vb lb b : UInt8} {n q pid : Ptr} {used k : Nat} {x : Slots}
open BankDomainStage

open BankFundMeta
variable (wire : BankObserved.Input s p xs len) (stage : Stage s t p xs k)
include wire stage

theorem original (hi : i < xs.length) (side : i = 2 ∨ k ≤ i)
    (check : t.mem (accPtr p xs i) = ABI.nonDupMarker) :
    (descriptor xs i).isDup = false := by
  by_cases dupe : (descriptor xs i).isDup = true
  · have off := accOffsetNat_succ hi
    rw [(List.getElem?_eq_some_iff.mp (BankTable.member hi)).choose_spec,
      SerializedAccSpec.stride,ite_eq_left dupe] at off
    have a := wire.wire.accPtr_toNat (Nat.le_of_lt hi)
    have b := wire.wire.accPtr_toNat (k := i+1) hi
    rw [stage.keep i hi side _ (Nat.le_refl _)
      (by simp only [show (8:Ptr).toNat = 8 by rfl] at off;omega)] at check
    exact BankShape.original (BankDescriptor.valid wire hi) check
  · exact Bool.eq_false_iff.mpr dupe

theorem slot (hi : i < xs.length) (side : i = 2 ∨ k ≤ i)
    (orig : (descriptor xs i).isDup = false) :
    BankSetupFresh.View s t p xs i := by
  have a := BankSetupFresh.view wire (initial s) hi orig
  have pad := (BankFundSpace.slot wire hi orig).pad
  have cap := (accPtr p xs (i+1)).toNat_lt
  have fixed : BankFrame.same s t (accPtr p xs i) 88 :=
    fun _ l r => stage.keep i hi side _ l (by omega)
  have pos : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have f : Fixed s t (accPtr p xs i) :=
    ⟨by omega,stage.level,fun q l r => fixed q l (by omega),
      fun q l r => fixed q (by omega) (by omega)⟩
  exact ⟨info f a.info,(bit f 1 (by decide)) ▸ a.signer,(bit f 2 (by decide)) ▸ a.writable,
    (bit f 3 (by decide)) ▸ a.executable,(BankFrame.word fixed f.fit 72 (by decide)).trans a.funds⟩

theorem linked (cnt : xs.length = 9) (hi : i < xs.length) (side : k ≤ i)
    (orig : BankCreateFresh.Slots xs i 8) :
    CreateFresh.Linked t (accPtr p xs 0) (accPtr p xs i) (accPtr p xs 8)
      (row s p xs 0) (row s p xs i) (row s p xs 8) (descriptor xs i).lamports := by
  have a := BankSetupFresh.view wire (initial s) (by omega) orig.payer
  have d := slot wire stage hi (.inr side) orig.dst
  have y := slot wire stage (by omega) (.inr (by omega)) orig.sys
  exact ⟨info stage.payer a.info,d.info,y.info,(bit stage.payer 1 (by decide)) ▸ a.signer,
    (bit stage.payer 2 (by decide)) ▸ a.writable,d.writable,y.executable,d.executable,
    d.funds,by rw [BankTable.size];exact UInt64.toNat_lt _⟩

theorem fresh (cnt : xs.length = 9) (hi : i < xs.length) (side : k ≤ i)
    (valid : Valid xs i 8) :
    CreateFresh.Linked t (accPtr p xs 0) (accPtr p xs i) (accPtr p xs 8)
      (row s p xs 0) (row s p xs i) (row s p xs 8) 0 :=
  valid.2 ▸ linked wire stage cnt hi side valid.1

theorem required (cnt : xs.length = 9) (hi : i < xs.length) (side : k ≤ i)
    (payer : (descriptor xs 0).isDup = false)
    (ok : Create.fresh (accPtr p xs 0) (accPtr p xs i) (accPtr p xs 8) t = .ok () u) :
    Valid xs i 8 ∧ t = u := by
  have marks := ok
  simp only [Create.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,requireWritable_ok_iff] at marks
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨b,rfl⟩,_,⟨_,rfl⟩,_,⟨c,rfl⟩,_⟩ := marks
  have slots : BankCreateFresh.Slots xs i 8 := ⟨payer,original wire stage hi (.inr side) b,
    original wire stage (by omega) (.inr (by omega)) c⟩
  obtain ⟨ready,eq⟩ := (CreateFresh.fresh (linked wire stage cnt hi side slots)).mp ok
  exact ⟨⟨slots,ready.2.2.2.1⟩,eq.symm⟩

end Program.BankDomainMeta
