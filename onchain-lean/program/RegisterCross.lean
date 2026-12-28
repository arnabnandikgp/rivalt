import RegisterWrite
import CreateSettle

namespace Program.RegisterCross
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage RegisterExec GovernInput GovernCheck

abbrev ix : Bytes := [231,1,228,224,229,212,172,2]
abbrev data (m : Raw) (b : UInt8) :=
  RegisterExec.record m.account.key (field m 10 32) 1 (Creation.zeros 4) 0 b
def initialized (e : Env) (m a : Raw) (b : UInt8) : Raw :=
  {a with account := {a.account with program := e.runtime.clearing},data := data m b}
def eligible (e : Env) (m : Raw) :=
  Registry.user e m 1 ∧ byte m 79 = 0 ∧ Registry.flat m

theorem host (e : Env) (hash : Registry.Digest) (o m a y out : Raw) :
    Registry.dispatch e hash ix [o,m,a,y] = some ([o,m,out,y],[]) ↔
    CreateFresh.Ready o a y 0 ∧ eligible e m ∧
    ∃ b, e.derive (seeds m) = some (a.account.key,b) ∧ out = initialized e m a b := by
  simp [Registry.dispatch,ix,Registry.crossRecord,Registry.execution,guard,Option.bind_eq_some_iff,
    Creation.init_iff,CreateFresh.Ready,eligible,seeds,initialized,data,RegisterExec.record,
    prefixBytes,List.append_assoc]
  exact ⟨fun ⟨pay,ok,prog,wr,ex,sz,witness⟩ => ⟨⟨pay,wr,prog,sz,ex⟩,ok,witness⟩,
    fun ⟨⟨pay,wr,prog,sz,ex⟩,ok,witness⟩ => ⟨pay,ok,prog,wr,ex,sz,witness⟩⟩

abbrev safety (p pid : Ptr) := Register.user p pid 1 6005

def ready (p : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr p
  SolanaM.require ((← loadU8 a 79) == 0) 6005
  Register.flat a

theorem gate {s : SvmState} {p : Ptr} {m : Raw}
    (im : BytesAt s (AccountView.dataPtr p) m.data) (len : m.data.length = 1698)
    (cap : Wire.read m.data 150 4 ≤ 16) :
    ready p s = if byte m 79 = 0 then
      if Registry.flat m then .ok () s else .err 6023 s
      else .err 6005 s := by
  have state : s.readU8 (AccountView.dataPtr p+79) = byte m 79 := AccountImage.asByte im 79 (by omega)
  simp only [ready,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,state,beq_iff_eq,SolanaM.require]
  by_cases ok : byte m 79 = 0
  · rw [ite_eq_left ok,ite_eq_left ok]
    exact RegisterFlat.flat im len cap
  · rw [ite_eq_right ok,ite_eq_right ok];rfl

def guards (p pid : Ptr) := safety p pid >>= fun _ => ready p

theorem checked {s : SvmState} {p pid : Ptr} {e : Env} {m : Raw}
    (h : RegisterGuard.User s p pid e m) :
    Spec s (guards p pid s) 104 (eligible e m) := by
  have first := RegisterGuard.user h 1 6005
  have last (t : SvmState) (ok : safety p pid s = .ok () t) (frame : Frame s t 104) :
      Spec t (ready p t) 0 (byte m 79 = 0 ∧ Registry.flat m) := by
    have user := first.iff.mp ⟨t,ok⟩
    simp only [Registry.user,Bool.and_eq_true,decide_eq_true_eq] at user
    apply asSpec
    intro u
    rw [gate (after h.info frame).bytes h.size user.2]
    by_cases active : byte m 79 = 0
    · by_cases flat : Registry.flat m = true <;> simp [active,flat,eq_comm]
    · simp [active]
  exact combine first last

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev margin (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 8

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 8) (count : xs.length = 4)
    (im : BytesAt s (OwnerPair.message i xs) ix) :
    Register.entry i s = Register.cross (payer i xs) (margin i xs) (dst i xs) (system i xs)
      (program i xs) s := by
  have num : Input.numAccounts i s = .ok 4 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse4_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0x02acd4e5e0e401e7 :=
    (AccountImage.tagEq im (by decide) _).mpr rfl
  unfold OwnerPair.message at head
  simp only [Register.entry,Bind.bind,SolanaM.bind,num,parse,
    show ((4:UInt64) == 6) = false by decide,show ((4:UInt64) == 5) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  unfold payer margin dst system program OwnerPair.program OwnerPair.message
  cases Register.cross (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (afterAccsPtr i xs+8+8) s <;> rfl

abbrev finish (p d : Ptr) := RegisterWrite.cross d (AccountView.dataPtr p+10)

theorem run {s post : SvmState} {g p d sys pid : Ptr} {o a y : Raw}
    (h : CreateFresh.Linked s g d sys o a y 0) :
    Register.cross g p d sys pid s = .ok () post ↔
    ∃ b w t u, Open s w g p d sys pid b ∧ save p d b w = .ok () t ∧
      guards p pid t = .ok () u ∧ finish p d u = .ok () post := by
  have parts : Register.cross g p d sys pid =
      (Register.execution g p d sys pid >>= fun _ =>
       guards p pid >>= fun _ => finish p d) := by
    simp only [guards,ready,GovernRole.assoc]
    rfl
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one,RegisterExec.run h]
  constructor
  · rintro ⟨t,⟨b,w,op,write⟩,u,valid,last⟩
    exact ⟨b,w,t,u,op,write,valid,last⟩
  · rintro ⟨b,w,t,u,op,write,valid,last⟩
    exact ⟨t,⟨b,w,op,write⟩,u,valid,last⟩

end Program.RegisterCross
