import LaneCashWitnesses

namespace Program.LaneCashCurrent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms roles bound current signed writable issued isolated directory)
open LaneCashPlan (Plan)
open LaneCashHost (clearing prepare separate)
open AccountView (dataPtr)
open LaneCashSample (Message)
open LaneCashSerialInput (shardOK)
variable {t : SvmState} {ip r m ix : Ptr} {a : Accounts} {rows : List Raw} {msg : Bytes}
    {plan : Plan} {ma : Ptr} {rt : LaneCashHost.Runtime} {env : FirmRule.Env} {rec : Ptr}

def authorized (env : FirmRule.Env) (a : Accounts) :=
  ((roles a).map (·.account.key)).Nodup ∧ a.owner.signer = true ∧ writable a = true ∧
  issued env a = true ∧ LaneCashWire.root env a = true ∧ isolated env a = true ∧
  directory env a = true ∧ shardOK a

def Front (env : FirmRule.Env) (a : Accounts) (msg : Bytes) :=
  signed msg = true ∧ authorized env a

theorem agreement (h : Front env a msg) :
    bound env a msg = current a (terms msg) := by
  obtain ⟨sig,uniq,owner,w,reg,m,ip,d,_⟩ := h
  simp only [bound,sig,decide_eq_true uniq,owner,w,reg,m,ip,d,Bool.true_and]

theorem necessary (ok : prepare rt a rows msg = some plan) :
    Front (clearing rt) a msg ∧ separate a rows = true ∧ current a (terms msg) = true := by
  simp [prepare,guard,Option.bind_eq_some_iff] at ok
  have valid := LaneCashPrior.funded ok.1.2.2
  have checked := ok.1.1
  simp only [bound,Bool.and_eq_true,decide_eq_true_eq,and_assoc] at checked
  obtain ⟨signed,uniq,o,w,reg,m,ip,d,fresh⟩ := checked
  exact ⟨⟨signed,uniq,o,w,reg,m,ip,d,valid.2.2.2⟩,ok.1.2.1,fresh⟩

theorem check (im : Message t ix msg)
    (m : BytesAt t (dataPtr ma) a.margin.data) (r : BytesAt t (dataPtr rec) a.execution.data)
    (ms : a.margin.data.length = 1698) (rs : a.execution.data.length = 124) :
    LaneCashAllocate.current ma rec ix t =
      if current a (terms msg) then .ok () t else .err 6023 t := by
  have size := im.length
  have x : (t.readU64 (dataPtr ma+101)).toNat = read a.margin.data 101 8 := read64 m 101 (by omega)
  have y : (t.readU64 (dataPtr rec+108)).toNat = read a.execution.data 108 8 := read64 r 108 (by omega)
  have a1 : (t.readU64 (ix+17)).toNat = read msg 17 8 := read64 im.image 17 (by omega)
  have a2 : (t.readU64 (ix+25)).toNat = read msg 25 8 := read64 im.image 25 (by omega)
  have eq : ((t.readU64 (dataPtr ma+101) == t.readU64 (ix+17)) &&
      (t.readU64 (dataPtr rec+108) == t.readU64 (ix+25))) = current a (terms msg) := by
    apply Bool.eq_iff_iff.mpr
    simp only [current,terms,Bool.and_eq_true,beq_iff_eq,← UInt64.toNat_inj,x,y,a1,a2]
  simp only [LaneCashAllocate.current,Bind.bind,SolanaM.bind,loadU64,rawLoadU64]
  rw [eq]
  cases current a (terms msg) <;> rfl

end Program.LaneCashCurrent
