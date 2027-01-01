import LaneCashPageKinds
import LaneEndProjected

namespace Program.LaneCashProjectedKeys
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts roles bound issued isolated directory)
open LaneCashHost (separate execute)
open Governance (Env)
open LaneCashSerialInput (data)
open LaneCashOpen (rejected)
open LaneCashPlan (Plan)
open LaneCashReceipt (Allowed)
open LaneCashWitnessKinds (Derived Kind)
variable {s z : SvmState} {a : Accounts} {rt : LaneCashHost.Runtime}
    {p m ip l b r d reg o rec layout pos : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
    {x y owner : Raw} {e : FirmRule.Env} {msg : Bytes} {rows accountsIn : List Raw}
    {tags : List UInt8} {env : Env} {plan : Plan} {k : Key} {out : Venue.Tick.Change}

structure Consistent (env : Env) (rows : List Raw) : Prop where
  same : ∀ x ∈ rows, ∀ y ∈ rows, x.account.key = y.account.key → x.data = y.data
  signer : ∀ x ∈ rows, x.signer = true → ¬ Derived env x.account.key

theorem classOf (ok : bound e a msg = true) (mem : x ∈ roles a)
    (readOnly : x.account.key ∉ LaneCashHost.fixed a)
    (other : x ≠ a.owner) : ¬ Kind x := by
  obtain ⟨_,_,_,_,_,_,_,_,_,reg,_,pos,dir,_⟩ := LaneCashAccess.admission.mp ok
  simp only [issued,isolated,directory,FirmWriteRule.records,FirmWriteRule.record,
    Bool.and_eq_true,beq_iff_eq] at reg pos dir
  have tags : LaneEndWire.budgetTag ≠ LaneEndWire.ledgerTag := by decide
  simp only [LaneCashHost.fixed,List.map_cons,List.map_nil,List.mem_cons,List.not_mem_nil,
    or_false,not_or] at readOnly
  simp only [roles,List.mem_cons,List.not_mem_nil,or_false] at mem
  unfold Kind
  rcases mem with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl <;> grind only

theorem noWriters (apart : separate a rows = true) (inside : y ∈ rows) :
    y.account.key ∉ LaneCashHost.fixed a := by
  simp only [separate,Bool.and_eq_true,List.all_eq_true,Bool.not_eq_true',Bool.eq_false_iff] at apart
  exact fun mem => apart.2 _ inside (List.contains_iff_mem.mpr mem)

theorem unique (bank : Consistent rt.venue (roles a ++ rows)) (ok : Allowed rt a rows msg plan out) :
    ((roles a ++ rows).map (·.account.key)).Nodup := by
  rw [List.map_append,List.nodup_append]
  refine ⟨(LaneCashAccess.admission.mp ok.1).2.2.2.1,(LaneCashConservation.counted ok).2.1,?_⟩
  intro k left l right eq
  subst l
  obtain ⟨x,hx,rfl⟩ := List.mem_map.mp left
  obtain ⟨y,hy,same⟩ := List.mem_map.mp right
  obtain ⟨d,z,hz,eq,kind⟩ := LaneCashPageKinds.allRows ok y hy
  have name := eq.trans same
  have mem := List.mem_append_left rows hx
  have data := bank.same z (List.mem_append_right _ hz) x mem name
  have owner : x ≠ a.owner := by
    intro sameOwner
    subst x
    rw [same] at d
    exact bank.signer _ mem (LaneCashAccess.authority ok.1).1 d
  have away := noWriters ok.2.1 hy
  rw [same] at away
  apply classOf ok.1 hx away owner
  unfold Kind at kind ⊢
  rwa [data] at kind

theorem rejected (bank : Consistent rt.venue accountsIn)
    (rows : LaneEndProjected.Matches s p xs keys accountsIn)
    (dup : ¬ BankAlias.Distinct keys xs.length) :
    let host := execute rt msg accountsIn
    host.committed = false ∧ host.rows = accountsIn ∧ LaneCashHost.logs host = [] := by
  unfold execute
  split
  · rename_i o d r m l ip b layout rec tail
    let pre : Accounts := ⟨o,d,r,m,l,ip,b,layout,rec⟩
    have no : ¬ ∃ plan out, Allowed rt pre tail msg plan out :=
      fun ⟨_,_,ok⟩ => dup (LaneEndProjected.names rows (unique bank ok))
    have undone := LaneCashReceipt.refused no
    exact ⟨undone.2.1,undone.1,undone.2.2.1⟩
  · exact ⟨rfl,rfl,rfl⟩

end Program.LaneCashProjectedKeys
