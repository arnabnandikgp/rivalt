import PackedWitness
import CrossApproval
import CollectView

namespace Program.LegacySearch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSearch (search)
open CollectTable (Table entries)
open CollectSequence (bind)
open AccountImage (KeyAt keyEq)
variable {s : SvmState} {first n q pid used : Ptr} {xs : List Raw} {legacy owner : Key}

theorem found (tab : Table s first xs) (size : n.toNat = xs.length)
    (target : KeyAt s q legacy) (program : KeyAt s pid owner) :
    match RiskWire.lookup xs legacy with
    | none => PackedWitness.seek first n q pid used s = .err 6025 s
    | some x => ∃ i : Ptr, i.toNat < xs.length ∧ xs[i.toNat]? = some x ∧
        PackedWitness.seek first n q pid used s =
          if x.account.program = owner then .err 6025 s else .ok (used ||| (1 <<< i)) s := by
  obtain ⟨left,hit,le,post⟩ := search xs target (entries tab) size
  rw [PackedWitness.seek,bind hit]
  cases eq : RiskWire.lookup xs legacy with
  | none =>
    rw [eq] at post
    have z : left = 0 := post
    rw [z];rfl
  | some x =>
    rw [eq] at post
    obtain ⟨nz,item,_⟩ := post
    have idx : (n-left).toNat < xs.length := by
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le)]
      omega
    obtain ⟨addr,skip,view⟩ := CollectTable.read tab item
    have ownerAt : KeyAt s (AccountView.ownerPtr addr) x.account.program :=
      view.info.program.bytes.data
    have ok : (left != 0 && left <= n) = true := by
      rw [Bool.and_eq_true,bne_iff_ne,decide_eq_true_eq]
      exact ⟨by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega,
        UInt64.le_iff_toNat_le.mpr le⟩
    have pass : SolanaM.require (left != 0 && left <= n) 6025 s = .ok () s := by
      rw [ok];rfl
    refine ⟨n-left,idx,item,?_⟩
    rw [bind pass,bind skip]
    have same : pubkeyEq (AccountView.ownerPtr addr) pid s = .ok (x.account.program == owner) s := by
      refine (pubkeyEq_ok_iff ..).mpr ⟨?_,rfl⟩
      rw [Bool.eq_iff_iff,beq_iff_eq,decide_eq_true_eq,keyEq ownerAt program]
    rw [bind same]
    by_cases owned : x.account.program = owner
    · rw [ite_eq_left owned,owned,beq_self_eq_true];rfl
    · rw [ite_eq_right owned,Bool.eq_false_iff.mpr (mt beq_iff_eq.mp owned)];rfl

end Program.LegacySearch
