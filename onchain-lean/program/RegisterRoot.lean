import RegisterNode
import RegisterWrite

namespace Program.RegisterRoot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateGrantStore

abbrev tag : Bytes := [245,184,120,68,48,199,119,65]
def payload (side : UInt8) (shard : UInt16) := [side] ++ encode 2 shard.toNat
def ix (side : UInt8) (shard : UInt16) := tag ++ payload side shard
def seeds (a : Raw) (side : UInt8) (shard : UInt16) :=
  [Creation.seed "rdir",field a 42 4,[side],encode 2 shard.toNat,[10],Creation.zeros 8]
def record (mid : Bytes) (side : UInt8) (shard : UInt16) (b : UInt8) :=
  [139,128,90,58,64,155,140,140,7,b] ++ (mid ++ payload side shard ++ [10] ++ Creation.zeros 16)
def initialized (e : Env) (a d : Raw) (side : UInt8) (shard : UInt16) (b : UInt8) : Raw :=
  {d with account := {d.account with program := e.runtime.clearing}, data := record (field a 42 4) side shard b}
abbrev valid (a : Raw) (side : UInt8) (shard : UInt16) :=
  side ≤ 1 ∧ shard.toNat < Wire.read a.data 54 2

theorem host (e : Env) (hash : Registry.Digest) (o a d y out : Raw) (side : UInt8) (shard : UInt16) :
    Registry.dispatch e hash (ix side shard) [o,a,d,y] = some ([o,a,out,y],[]) ↔
    CreateFresh.Ready o d y 0 ∧ Registry.layoutOK e a ∧ valid a side shard ∧
    ∃ b, e.derive (seeds a side shard) = some (d.account.key,b) ∧
      out = initialized e a d side shard b := by
  have first : (ix side shard).take 8 = tag := rfl
  have n : (ix side shard).length = 11 := by simp [ix,tag,payload,width]
  have b : UInt8.ofNat (Wire.read (ix side shard) 8 1) = side := by
    have s : ((ix side shard).drop 8).take 1 = [side] := rfl
    simp [Wire.read,s,decode]
  have k : Wire.read (ix side shard) 9 2 = shard.toNat := by
    have s : ((ix side shard).drop 9).take 2 = encode 2 shard.toNat := rfl
    rw [Wire.read,s,roundTrip _ _ shard.toNat_lt]
  have tail : Creation.zeros 8 ++ Creation.zeros 8 = Creation.zeros 16 := rfl
  simp [Registry.dispatch,first,n,b,k,tag,Registry.root,Registry.node,guard,Option.bind_eq_some_iff,
    Creation.init_iff,CreateFresh.Ready,valid,seeds,initialized,record,payload,List.append_assoc,tail]
  exact ⟨fun ⟨pay,⟨lay,ok⟩,prog,wr,ex,sz,witness⟩ =>
      ⟨⟨pay,wr,prog,sz,ex⟩,lay,ok,witness⟩,
    fun ⟨⟨pay,wr,prog,sz,ex⟩,lay,ok,witness⟩ =>
      ⟨pay,⟨lay,ok⟩,prog,wr,ex,sz,witness⟩⟩

def gate (l msg : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 msg 8) <= 1 && (← loadU16 msg 9) < (← loadU16 l 54)) 6021

theorem step {s : SvmState} {l msg : Ptr} {a : Raw} {side : UInt8} {shard : UInt16}
    (im : BytesAt s l a.data) (len : a.data.length = 64)
    (data : BytesAt s (msg+8) (payload side shard)) :
    gate l msg s = if valid a side shard then .ok () s else .err 6021 s := by
  have c : s.readU8 (msg+8) = side := by
    have eq := data.data 0 (by simp [payload])
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
    exact eq
  have index := OwnerRead.read16 data 1 (by simp [payload,width])
  have field : ((payload side shard).drop 1).take 2 = encode 2 shard.toNat := rfl
  rw [UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat 1 = 9 by rfl,Wire.read,field,
    roundTrip 2 _ shard.toNat_lt] at index
  have count : (s.readU16 (l+54)).toNat = Wire.read a.data 54 2 := OwnerRead.read16 im 54 (by omega)
  have ok : s.readU16 (msg+9) < s.readU16 (l+54) ↔ shard.toNat < Wire.read a.data 54 2 := by
    rw [UInt16.lt_iff_toNat_lt,index,count]
  simp only [gate,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU16,rawLoadU16,c,
    SolanaM.require,Bool.and_eq_true,decide_eq_true_eq,ok,valid]
  split <;> rfl

def save (l d msg : Ptr) : SolanaM Unit := do
  let out := AccountView.dataPtr d
  storeU32 out 10 (← loadU32 l 42)
  memcpy (out+14) (msg+8) 3
  storeU8 out 17 10

theorem written {w : SvmState} {l d msg : Ptr} {mid : Bytes} {side : UInt8} {shard : UInt16}
    (im : BytesAt w (AccountView.dataPtr d) (Creation.zeros 34))
    (market : BytesAt w (l+42) mid) (len : mid.length = 4)
    (data : BytesAt w (msg+8) (payload side shard))
    (left : Apart (AccountView.dataPtr d) (l+42) 34 4)
    (right : Apart (AccountView.dataPtr d) (msg+8) 34 3) (b : UInt8) :
    ∃ post, save l d msg (RegisterNode.header w d b) = .ok () post ∧
      Updated w post (AccountView.dataPtr d) (record mid side shard b) := by
  have n : (Creation.zeros 34).length = 34 := List.length_replicate
  have init := start im (by rw [n];decide) RegisterNode.tag b
  have key := CreateStore.preserved init.2 market (by rw [full init,n,len];exact left)
  have first := copyId init.2.data key len 10 (by rw [full init,n];decide)
  have id := push init (by simp [width]) (by rw [len,n];decide) first
  have size : (payload side shard).length = 3 := by simp [payload,width]
  obtain ⟨op,next⟩ := CreateMarginStore.append id data 14 3 (by simp [width,len]) size
    (by decide) (by rw [n];decide) (by rw [n,size];exact right)
  have level := StoreImage.byte next.2.data 17 10 (by rw [full next,n];decide)
  have all := (push next (by simp [width,len,size]) (by rw [n];decide) level).2
  have idx : (encode 8 RegisterNode.tag.toNat ++ [7,b] ++ mid ++ payload side shard ++ [10]).length = 18 :=
    by simp [width,len,size]
  have tail : (Creation.zeros 34).drop 18 = Creation.zeros 16 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  rw [idx,tail] at all
  simp only [List.append_assoc] at all
  have eq : encode 8 RegisterNode.tag.toNat ++ ([7,b] ++ (mid ++ (payload side shard ++
      ([10] ++ Creation.zeros 16)))) = record mid side shard b := by
    simp only [record,List.append_assoc];rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [save,RegisterNode.header,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,
    storeU32,rawStoreU32]
  rw [show UInt64.ofNat 10 = 10 by rfl] at op
  rw [op]
  rfl

end Program.RegisterRoot
