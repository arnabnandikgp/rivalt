import LaneCashWire

namespace Program.LaneCashAccess
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire

variable {e : FirmRule.Env} {a : Accounts} {msg : Bytes}

theorem admission : bound e a msg = true ↔
    msg.take 8 = selector ∧ 33 ≤ msg.length ∧ read msg 16 1 ≤ 1 ∧
    ((roles a).map (·.account.key)).Nodup ∧ a.owner.signer = true ∧
    a.margin.account.writable = true ∧ a.lane.account.writable = true ∧
    a.position.account.writable = true ∧ a.execution.account.writable = true ∧
    issued e a = true ∧ root e a = true ∧ isolated e a = true ∧ directory e a = true ∧
    read a.margin.data 101 8 = read msg 17 8 ∧ read a.execution.data 108 8 = read msg 25 8 := by
  simp only [bound,signed,writable,current,terms,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,and_assoc]

theorem authority (ok : bound e a msg = true) :
    a.owner.signer = true ∧ key a.registration 46 = a.owner.account.key ∧
    key a.registration 78 = a.margin.account.key ∧ key a.margin 42 = a.owner.account.key ∧
    key a.lane 10 = a.registration.account.key ∧ byte a.lane 190 = 1 ∧
    key a.lane 46 = a.position.account.key ∧ key a.position 10 = a.margin.account.key ∧
    key a.execution 10 = a.position.account.key ∧ key a.execution 42 = a.domain.account.key := by
  obtain ⟨_,_,_,_,owner,_,_,_,_,reg,m,ip,r,_⟩ := admission.mp ok
  simp only [issued,FirmWriteRule.registered,root,isolated,directory,
    Bool.and_eq_true,beq_iff_eq,and_assoc] at reg m ip r
  obtain ⟨_,_,_,_,_,signer,_,_,_,lane,_,active,_,margin⟩ := reg
  obtain ⟨_,_,_,_,account,_⟩ := m
  obtain ⟨position,_,_,_,parent,_⟩ := ip
  obtain ⟨_,_,_,_,_,_,_,_,target,domain,_⟩ := r
  exact ⟨owner,signer,margin,account,lane,active,position,parent,target,domain⟩

theorem clear (ok : bound e a msg = true) :
    let m := a.margin
    read m.data 150 4 ≤ 16 ∧ byte m 78 = 0 ∧ byte m 79 = 1 ∧ read m.data 80 2 = 0 ∧
    byte m 82 = 0 ∧ word m 91 = 0 ∧ word m (154 + 96*read m.data 150 4) = 0 ∧
    ∀ i, i < read m.data 150 4 → slotClear m i = true := by
  obtain ⟨_,_,_,_,_,_,_,_,_,_,m,_⟩ := admission.mp ok
  simp only [root,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,and_assoc] at m
  obtain ⟨_,width,_,_,_,_,mode,kind,shard,active,empty⟩ := m
  exact ⟨width,mode,kind,shard,active,Venue.Owner.clear_iff _ |>.mp empty⟩

theorem fresh (ok : bound e a msg = true) :
    current a (terms msg) = true ∧
    ((terms msg).into = false ↔ read msg 16 1 = 0) := by
  obtain ⟨_,_,flag,_,_,_,_,_,_,_,_,_,_,hm,hr⟩ := admission.mp ok
  simp only [current,terms,hm,hr,beq_self_eq_true,Bool.and_self,true_and,beq_eq_false_iff_ne]
  omega

end Program.LaneCashAccess
