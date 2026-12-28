import RegisterTree
import RegisterProof

namespace Program.RegisterChild
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage

abbrev tag : Bytes := [54,176,45,16,14,53,132,255]
def payload (level : UInt8) (path : UInt64) := [level] ++ encode 8 path.toNat
def ix (level : UInt8) (path : UInt64) := tag ++ payload level path
def seeds (a : Raw) (level : UInt8) (path : UInt64) :=
  [Creation.seed "rdir",field a 10 4,[byte a 14],field a 15 2,[level],encode 8 path.toNat]
def record (a : Raw) (level : UInt8) (path : UInt64) (b : UInt8) :=
  [139,128,90,58,64,155,140,140,7,b] ++ (field a 10 7 ++ payload level path ++ Creation.zeros 8)
def initialized (e : Env) (a d : Raw) (level : UInt8) (path : UInt64) (b : UInt8) : Raw :=
  {d with account := {d.account with program := e.runtime.clearing}, data := record a level path b}
abbrev valid (a : Raw) (level : UInt8) (path : UInt64) :=
  Registry.branch (byte a 17).toNat (Wire.read a.data 18 8) level.toNat path.toNat

theorem identity (a : Raw) (len : a.data.length = 34) :
    field a 10 7 = field a 10 4 ++ [byte a 14] ++ field a 15 2 := by
  have mid : field a 14 1 = [byte a 14] := by
    have size : (field a 14 1).length = 1 := by simp [field,len]
    have val : byte a 14 = UInt8.ofNat (decode (field a 14 1)) := rfl
    rw [val]
    generalize field a 14 1 = xs at size ⊢
    obtain ⟨x,rfl⟩ := List.length_eq_one_iff.mp size
    simp [decode]
  rw [← mid,List.append_assoc]
  unfold field
  rw [show 7 = 4+(1+2) by rfl,List.take_add,List.drop_drop,List.take_add,List.drop_drop]

theorem host (e : Env) (hash : Registry.Digest) (o a d y par out : Raw) (level : UInt8)
    (path : UInt64) (len : a.data.length = 34) :
    Registry.dispatch e hash (ix level path) [o,a,d,y] = some ([o,par,out,y],[]) ↔
    CreateFresh.Ready o d y 0 ∧ Registry.directory e a ∧ valid a level path ∧
    par = Registry.mark a path.toNat ∧ ∃ b, e.derive (seeds a level path) = some (d.account.key,b) ∧
      out = initialized e a d level path b := by
  have first : (ix level path).take 8 = tag := rfl
  have size : (ix level path).length = 17 := by simp [ix,tag,payload,width]
  have b : UInt8.ofNat (Wire.read (ix level path) 8 1) = level := by
    have s : ((ix level path).drop 8).take 1 = [level] := rfl
    simp [Wire.read,s,decode]
  have k : Wire.read (ix level path) 9 8 = path.toNat := by
    have s : ((ix level path).drop 9).take 8 = encode 8 path.toNat := rfl
    rw [Wire.read,s,roundTrip _ _ path.toNat_lt]
  simp [Registry.dispatch,first,size,b,k,tag,Registry.child,Registry.node,guard,Option.bind_eq_some_iff,
    Creation.init_iff,CreateFresh.Ready,valid,seeds,initialized,record,payload,List.append_assoc,
    identity a len,Prod.exists]
  exact ⟨fun ⟨pay,⟨lay,ok⟩,⟨prog,wr,ex,sz,witness⟩,eq⟩ =>
      ⟨⟨pay,wr,prog,sz,ex⟩,lay,ok,eq.symm,witness⟩,
    fun ⟨⟨pay,wr,prog,sz,ex⟩,lay,ok,eq,witness⟩ =>
      ⟨pay,⟨lay,ok⟩,⟨prog,wr,ex,sz,witness⟩,eq.symm⟩⟩

def gate (parent msg : Ptr) : SolanaM UInt64 := do
  let level ← loadU8 msg 8
  let path ← loadU64 msg 9
  let up ← loadU8 parent 17
  SolanaM.require (level < 10 && level+1 == up && (path >>> 6) == (← loadU64 parent 18) &&
    (up != 10 || path < 16)) 6021
  return path

theorem step {s : SvmState} {parent msg : Ptr} {a : Raw} {level : UInt8} {path : UInt64}
    (im : BytesAt s parent a.data) (len : a.data.length = 34)
    (data : BytesAt s (msg+8) (payload level path)) :
    gate parent msg s = if valid a level path then .ok path s else .err 6021 s := by
  have c : s.readU8 (msg+8) = level := by
    have eq := data.data 0 (by simp [payload])
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
    exact eq
  have index := read64 data 1 (by simp [payload,width])
  have field : ((payload level path).drop 1).take 8 = encode 8 path.toNat := rfl
  rw [UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat 1 = 9 by rfl,Wire.read,field,
    roundTrip 8 _ path.toNat_lt] at index
  have up : s.readU8 (parent+17) = byte a 17 := AccountImage.asByte im 17 (by omega)
  have base : (s.readU64 (parent+18)).toNat = Wire.read a.data 18 8 := read64 im 18 (by omega)
  have rule := RegisterProof.branch (byte a 17) level (s.readU64 (parent+18)) path
  rw [← Registry.branch_iff,base] at rule
  simp only [gate,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,c,
    UInt64.toNat_inj.mp index,up,SolanaM.require,rule,valid]
  by_cases good : valid a level path = true
  · unfold valid at good
    rw [ite_eq_left good,ite_eq_left good];rfl
  · unfold valid at good
    rw [ite_eq_right good,ite_eq_right good];rfl

def save (p d msg : Ptr) : SolanaM Unit := do
  let out := AccountView.dataPtr d
  memcpy (out+10) (p+10) 7
  memcpy (out+17) (msg+8) 9

def finish (p d msg : Ptr) : SolanaM Unit := do
  let path ← gate p msg
  Register.mark p path
  save p d msg

open RegisterTree

def args (x : Slots) (s : SvmState) :=
  let a := AccountView.dataPtr x.src
  let b := s.stackSp-168
  RegisterTree.setup {s with stackSp := b} b (a+10) (a+14) (a+15) (x.msg+8) (x.msg+9)

def child (x : Slots) : Plan :=
  ⟨Register.directory x.src x.pid,fun s => s.stackSp-168,args x,
    finish (AccountView.dataPtr x.src) x.dst x.msg⟩

theorem parts (x : Slots) :
    Register.child x.g x.src x.dst x.sys x.pid x.msg = issue x (child x) := by
  have eq : finish (AccountView.dataPtr x.src) x.dst x.msg = (do
      let a := AccountView.dataPtr x.src
      let level ← loadU8 x.msg 8
      let path ← loadU64 x.msg 9
      let parent ← loadU8 a 17
      SolanaM.require (level < 10 && level+1 == parent && (path >>> 6) == (← loadU64 a 18) &&
        (parent != 10 || path < 16)) 6021
      Register.mark a path
      save a x.dst x.msg : SolanaM Unit) := by
    simp only [finish,gate,GovernRole.assoc,CreateInvoke.pureBind]
  unfold issue child
  rw [show (Plan.finish ⟨Register.directory x.src x.pid,fun s => s.stackSp-168,args x,
    finish (AccountView.dataPtr x.src) x.dst x.msg⟩) = _ from eq]
  rfl

theorem childRoute {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 17) (count : xs.length = 4) (level : UInt8) (path : UInt64)
    (im : BytesAt s (OwnerPair.message i xs) (RegisterChild.ix level path)) :
    Register.entry i s = issue (slots i xs 17) (child (slots i xs 17)) s := by
  have n : Input.numAccounts i s = .ok 4 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse4_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0xff84350e102db036 :=
    (AccountImage.tagEq im (by simp [RegisterChild.ix,RegisterChild.tag]) _).mpr rfl
  unfold OwnerPair.message at head
  rw [← parts]
  unfold slots OwnerPair.program OwnerPair.message
  simp only [Register.entry,Bind.bind,SolanaM.bind,n,parse,
    show ((4:UInt64) == 6) = false by decide,show ((4:UInt64) == 5) = false by decide,
    show ((17:UInt64) == 8) = false by decide,
    show ((17:UInt64) == 11) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  cases Register.child (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (afterAccsPtr i xs+8+17) (afterAccsPtr i xs+8) s <;> rfl

end Program.RegisterChild
