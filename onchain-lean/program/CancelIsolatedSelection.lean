import CancelIsolatedBank

namespace Program.CancelIsolatedSelection
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelGateResult (Ready)
open CancelGateInput (rows)
open GovernInput (Frame)
open CancelIsolatedIndex (rest Original)
open CancelIsolatedBank (target position search load Service Valid)
open BankTable (descriptor record)
open BankWithdrawalTable (segment)
variable {s t u : SvmState} {p len height i bits : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used j n : Nat} {keys : Nat → Key} {prior : List Key}

structure Tail (xs : List SerializedAccSpec) (keys : Nat → Key) : Prop where
  canonical : BankAlias.Canonical xs keys
  original : Original xs

def Chosen (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) (i : Ptr) :=
  RiskWire.lookup (rest s p xs) (target s p xs) = some (position s p xs i) ∧
    (rest s p xs)[i.toNat]? = some (position s p xs i) ∧ Valid s p xs e i

theorem entry (lt : i.toNat < xs.length-7) :
    (rest s p xs)[i.toNat]? = some (position s p xs i) := by
  simp [rest,segment,lt,position]

variable (tail : Tail xs keys)
include tail

theorem uniqueSegment (lo : 7 ≤ j) (hi : j+n ≤ xs.length) :
    ((segment s p xs j n).map (·.account.key)).Nodup := by
  induction n generalizing j with
  | zero => simp [segment]
  | succ n ih =>
    rw [segment,List.range'_succ,List.map_cons,List.map_cons,List.nodup_cons]
    refine ⟨?_,ih (by omega) (by omega)⟩
    intro mem
    obtain ⟨x,hx,key⟩ := List.mem_map.mp mem
    obtain ⟨k,hk,rfl⟩ := List.mem_map.mp hx
    obtain ⟨b,hb,rfl⟩ := List.mem_range'.mp hk
    simp only [Nat.one_mul] at key
    have a := tail.canonical.named j (by omega) (tail.original _ lo (by omega))
    have later := tail.original (j+1+b) (by omega) (by omega)
    have z := tail.canonical.named (j+1+b) (by omega) later
    have dup := (tail.canonical.repeated (j+1+b) (by omega)).mpr
      ⟨j,by omega,a.symm.trans (key.symm.trans z)⟩
    rw [later] at dup
    contradiction

theorem unique (many : 7 ≤ xs.length) : ((rest s p xs).map (·.account.key)).Nodup :=
  uniqueSegment tail (by decide) (by omega)

variable (ready : Ready s p xs len height e packed)
include ready

theorem tracked (pick : Chosen s p xs e i) (seen : CollectMask.Tracked bits (rest s p xs) prior) :
    CollectMask.Tracked (bits ||| (1 <<< i)) (rest s p xs) (target s p xs :: prior) := by
  have cap := ready.2.2.2.1
  have bound := (List.getElem?_eq_some_iff.mp pick.2.1).1
  rw [CancelIsolatedIndex.length] at bound
  rw [← (RiskWire.lookup_bound pick.1).2]
  exact CollectTracked.add (unique tail ready.1.1) seen pick.2.1 (CollectLookup.shift _ i (by omega))

variable (h : CancelGateRaw.Runtime s p xs len e) (fr : Frame s t used)
include h fr

theorem lookup : search p xs t = .ok i t ↔
    RiskWire.lookup (rest s p xs) (target s p xs) = some (position s p xs i) ∧
      (rest s p xs)[i.toNat]? = some (position s p xs i) := by
  have sel := CancelIsolatedIndex.lookup h.bank fr ready.1.1
    (CancelIsolatedBank.keyAt h ready fr) tail.original
  cases eq : RiskWire.lookup (rest s p xs) (target s p xs) with
  | none =>
    rw [eq] at sel
    simp [search,sel]
  | some ip =>
    rw [eq] at sel
    obtain ⟨idx,op,found⟩ := sel
    have step : search p xs t = .ok idx t := op
    constructor
    · intro got
      have same := (SvmStep.ok.inj (step.symm.trans got)).1
      subst idx
      have lt := (List.getElem?_eq_some_iff.mp found).1
      rw [CancelIsolatedIndex.length] at lt
      exact ⟨found.symm.trans (entry lt),entry lt⟩
    · rintro ⟨same,hit⟩
      rw [← same] at hit
      have a : ((rest s p xs).map (·.account.key))[i.toNat]? = some ip.account.key := by
        rw [List.getElem?_map,hit];rfl
      have b : ((rest s p xs).map (·.account.key))[idx.toNat]? = some ip.account.key := by
        rw [List.getElem?_map,found];rfl
      obtain ⟨_,one⟩ := List.getElem?_eq_some_iff.mp a
      obtain ⟨_,two⟩ := List.getElem?_eq_some_iff.mp b
      have nodup := unique (s:=s) (p:=p) tail ready.1.1
      have sameIdx : i = idx := UInt64.toNat_inj.mp (nodup.getElem_inj.mp (one.trans two.symm))
      exact sameIdx.symm ▸ step

theorem accepted (room : 112 ≤ t.stackSp.toNat) (svc : Service s t p len xs e) :
    (∃ u, load p len xs t = .ok i u) ↔ Chosen s p xs e i := by
  rw [CancelIsolatedBank.accepted h ready fr room svc,lookup tail ready h fr,Chosen,and_assoc]

end Program.CancelIsolatedSelection
