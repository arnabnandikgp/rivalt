import RegisterFrame
import CreateMargin

namespace Program.RegisterResidual
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateBank

abbrev ix : Bytes := [194,23,98,4,101,232,40,3]
abbrev disc : Ptr := 0x0e0fb2e4ecaecd73
def seeds (d m : Raw) :=
  [Creation.seed "trader_residual",asBytes d.account.key,field m 42 32,Creation.zeros 2]
def record (x : Key) (owner : Bytes) (b : UInt8) :=
  [115,205,174,236,228,178,15,14,7,b] ++ (asBytes x ++ owner ++ Creation.zeros 26)
def initialized (e : Env) (d m a : Raw) (b : UInt8) : Raw :=
  {a with account := {a.account with program := e.runtime.clearing}, data := record d.account.key (field m 42 32) b}
def eligible (e : Env) (d m : Raw) :=
  Registry.user e m 0 ∧ key m 10 = d.account.key ∧ Wire.read m.data 80 2 = 0 ∧ byte m 79 ≤ 2

theorem host (e : Env) (hash : Registry.Digest) (o d m a y out : Raw) :
    Registry.dispatch e hash ix [o,d,m,a,y] = some ([o,d,m,out,y],[]) ↔
    CreateFresh.Ready o a y 0 ∧ Governance.domain e d ∧ eligible e d m ∧
    ∃ b, e.derive (seeds d m) = some (a.account.key,b) ∧ out = initialized e d m a b := by
  simp [Registry.dispatch,ix,Registry.residual,guard,Option.bind_eq_some_iff,
    Creation.init_iff,CreateFresh.Ready,eligible,seeds,initialized,record]
  exact ⟨fun ⟨pay,⟨dom,ok⟩,prog,wr,ex,sz,witness⟩ =>
      ⟨⟨pay,wr,prog,sz,ex⟩,dom,ok,witness⟩,
    fun ⟨⟨pay,wr,prog,sz,ex⟩,dom,ok,witness⟩ =>
      ⟨pay,⟨dom,ok⟩,prog,wr,ex,sz,witness⟩⟩

def save (dom ma d : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d disc b
  let out := AccountView.dataPtr d
  memcpy (out+10) (AccountView.keyPtr dom) 32
  memcpy (out+42) (AccountView.dataPtr ma+42) 32

theorem written {s : SvmState} {dom ma d : Ptr} {x : Key} {owner : Bytes}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 100))
    (key : BytesAt s (AccountView.keyPtr dom) (asBytes x))
    (data : BytesAt s (AccountView.dataPtr ma+42) owner) (len : owner.length = 32)
    (left : Apart (AccountView.dataPtr d) (AccountView.keyPtr dom) 100 32)
    (right : Apart (AccountView.dataPtr d) (AccountView.dataPtr ma+42) 100 32) (b : UInt8) :
    ∃ t, save dom ma d b s = .ok () t ∧ Updated s t (AccountView.dataPtr d) (record x owner b) := by
  have size : (Creation.zeros 100).length = 100 := List.length_replicate
  have lx : (asBytes x).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 100).length := by rw [size];decide
  have init := start im room disc b
  have step := (CreateStore.init im room disc b).1
  obtain ⟨first,h⟩ := CreateMarginStore.append init key 10 32 (by simp [width]) lx (by decide)
    (by rw [size];decide) (by rw [size,lx];exact left)
  obtain ⟨second,k⟩ := CreateMarginStore.append h data 42 32 (by simp [width,lx]) len (by decide)
    (by rw [size];decide) (by rw [size,len];exact right)
  have all := k.2
  have n : (encode 8 disc.toNat ++ [7,b] ++ asBytes x ++ owner).length = 74 := by
    simp [width,lx,len]
  have tail : (Creation.zeros 100).drop 74 = Creation.zeros 26 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  rw [n,tail] at all
  simp only [List.append_assoc] at all
  have eq : encode 8 disc.toNat ++ ([7,b] ++ (asBytes x ++ (owner ++ Creation.zeros 26))) =
      record x owner b := by simp only [record,List.append_assoc];rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [save,Bind.bind,SolanaM.bind,step,first,second]

def checkLink (dom ma : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr ma
  requireKeyEq (a+10) (AccountView.keyPtr dom)
  SolanaM.require ((← loadU16 a 80) == 0 && (← loadU8 a 79) <= 2) 6006

theorem link {s t : SvmState} {dom ma : Ptr} {d m : Raw}
    (im : GovernInput.Image s ma m) (len : m.data.length = 1698)
    (keyAt : Address.Stored s (AccountView.keyPtr dom) d.account.key) :
    checkLink dom ma s = .ok () t ↔
      (key m 10 = d.account.key ∧ Wire.read m.data 80 2 = 0 ∧ byte m 79 ≤ 2) ∧ t = s := by
  let a := AccountView.dataPtr ma
  have keyEq : readPubkey s (a+10) = readPubkey s (AccountView.keyPtr dom) ↔
      key m 10 = d.account.key := GovernInput.linked im keyAt 10 (by omega)
  have kind : s.mem (a+79) = byte m 79 := AccountImage.asByte im.bytes 79 (by omega)
  have shard : (s.readU16 (a+80)).toNat = Wire.read m.data 80 2 := OwnerRead.read16 im.bytes 80 (by omega)
  have zero : s.readU16 (a+80) = 0 ↔ Wire.read m.data 80 2 = 0 := by
    rw [← UInt16.toNat_inj,shard,UInt16.toNat_zero]
  unfold a at keyEq kind zero
  simp [checkLink,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,keyEq,kind,zero,and_assoc]

def guards (dom ma pid : Ptr) := Register.user ma pid 0 6006 >>= fun _ => checkLink dom ma

theorem checked {w : SvmState} {dom ma pid : Ptr} {e : Env} {d m : Raw}
    (user : RegisterGuard.User w ma pid e m)
    (key : Address.Stored w (AccountView.keyPtr dom) d.account.key) :
    GovernCheck.Spec w (guards dom ma pid w) 104 (eligible e d m) := by
  unfold guards eligible
  apply GovernCheck.combine (b := 0) (RegisterGuard.user user 0 6006)
  intro t _ frame
  exact GovernCheck.asSpec fun _ => link (d := d) (GovernInput.after user.info frame) user.size
    (GovernInput.keyAfter key frame)

end Program.RegisterResidual
