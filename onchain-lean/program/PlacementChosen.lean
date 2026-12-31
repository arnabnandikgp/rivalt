import PlacementPackedPass

namespace Program.PlacementChosen
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementBankTail (Tail)
open PlacementBankWitness (index)
variable {ip : Raw} {i clock : Ptr}

def cursor (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  accPtr p xs (10+i.toNat)

def Chosen (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (i : Ptr) (ip : Raw) : Prop :=
  RiskWire.lookup (rest s p xs) (key (rows s p xs).exec 10) = some ip ∧
    (rest s p xs)[i.toNat]? = some ip ∧ PlacementTable.Header ip e.runtime.clearing

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys) (fr : Frame s t used)
include h ready tail fr

theorem decision :
    index p len xs t = .ok i u ↔ (∃ ip, Chosen s p xs e i ip) ∧ u = t := by
  have found := PlacementBankWitness.lookup ready tail h fr
  cases sel : RiskWire.lookup (rest s p xs) (key (rows s p xs).exec 10) with
  | none =>
    rw [sel] at found
    simp [Chosen,sel,found]
  | some row =>
    rw [sel] at found
    obtain ⟨j,_,atIndex,_,_,_,ok⟩ := found
    rw [ok]
    constructor
    · rintro ⟨header,rfl,rfl⟩
      exact ⟨⟨row,sel,atIndex,header⟩,rfl⟩
    · rintro ⟨⟨ip,matchKey,hit,header⟩,same⟩
      rw [sel,Option.some.injEq] at matchKey
      subst ip
      have a : ((rest s p xs).map (·.account.key))[i.toNat]? = some row.account.key := by
        rw [List.getElem?_map,hit];rfl
      have b : ((rest s p xs).map (·.account.key))[j.toNat]? = some row.account.key := by
        rw [List.getElem?_map,atIndex];rfl
      obtain ⟨_,one⟩ := List.getElem?_eq_some_iff.mp a
      obtain ⟨_,two⟩ := List.getElem?_eq_some_iff.mp b
      exact ⟨header,UInt64.toNat_inj.mp
        ((PlacementBankTail.unique ready tail).getElem_inj.mp (one.trans two.symm)),same⟩

theorem located (selected : Chosen s p xs e i ip) :
    Input.skipAccounts (accPtr p xs 10) i t = .ok (cursor p xs i) t ∧
      Image t (cursor p xs i) ip := by
  have hit := PlacementBankWitness.lookup ready tail h fr
  rw [selected.1] at hit
  obtain ⟨j,lt,_,addr,skip,im,ok⟩ := hit
  have passed : index p len xs t = .ok i t := (decision h ready tail fr).mpr ⟨⟨ip,selected⟩,rfl⟩
  have eq := ((ok i t).mp passed).2.1
  subst j
  have many := ready.1.1
  have step := PlacementSeekWindow.advance h.bank fr (i:=10) (n:=i) rfl (by omega)
  have name := (SvmStep.ok.inj (skip.symm.trans step)).1
  subst addr
  have bound : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have level := fr.level
  exact ⟨step,CollectTable.image im (by omega)⟩

omit h fr in
theorem mark {prior : List Key} (selected : Chosen s p xs e i ip)
    (start : CollectMask.Tracked mask (rest s p xs) prior) :
    CollectMask.Tracked (mask ||| (1 <<< i)) (rest s p xs) (key (rows s p xs).exec 10 :: prior) := by
  have bound := PlacementBankTail.limit ready
  have indexBound := (List.getElem?_eq_some_iff.mp selected.2.1).1
  rw [← (RiskWire.lookup_bound selected.1).2]
  exact CollectTracked.add (PlacementBankTail.unique ready tail) start selected.2.1
    (CollectLookup.shift _ _ (by omega))

end Program.PlacementChosen
