import RegisterChildWrite
import CreateSingle

namespace Program.RegisterPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage RegisterTree

abbrev tag : Bytes := [20,97,74,161,90,250,122,198]
def ix (id : UInt64) := tag ++ encode 8 id.toNat
def seeds (a : Raw) (id : UInt64) :=
  [Creation.seed "tick",field a 10 4,[byte a 14],field a 15 2,encode 8 id.toNat]
def header (a : Raw) (id : UInt64) := field a 10 7 ++ encode 8 id.toNat ++ encode 8 1
def record (a : Raw) (id : UInt64) (b : UInt8) :=
  [238,177,195,156,207,197,64,131,7,b] ++ (header a id ++ Creation.zeros 4360)
def event (a d : Raw) (id : UInt64) :=
  [69,204,227,145,209,167,37,156,7] ++ header a id ++ asBytes d.account.key
def initialized (e : Env) (a d : Raw) (id : UInt64) (b : UInt8) : Raw :=
  {d with account := {d.account with program := e.runtime.clearing}, data := record a id b}
abbrev valid (a : Raw) (id : UInt64) :=
  byte a 17 == 0 && Wire.read a.data 18 8 == Registry.biased id.toNat / 64

theorem host (e : Env) (hash : Registry.Digest) (o a d y par out : Raw) (id : UInt64) (ev : Bytes) :
    Registry.dispatch e hash (ix id) [o,a,d,y] = some ([o,par,out,y],[ev]) ↔
    CreateFresh.Ready o d y 0 ∧ Registry.directory e a ∧ valid a id ∧
    par = Registry.mark a (Registry.biased id.toNat) ∧ ev = event a d id ∧
    ∃ b, e.derive (seeds a id) = some (d.account.key,b) ∧ out = initialized e a d id b := by
  have first : (ix id).take 8 = tag := rfl
  have size : (ix id).length = 16 := by simp [ix,tag,width]
  have k : Wire.read (ix id) 8 8 = id.toNat := by
    have s : ((ix id).drop 8).take 8 = encode 8 id.toNat := rfl
    rw [Wire.read,s,roundTrip _ _ id.toNat_lt]
  simp [Registry.dispatch,first,size,k,tag,Registry.page,guard,Option.bind_eq_some_iff,
    Creation.init_iff,CreateFresh.Ready,valid,seeds,initialized,record,event,header,
    List.append_assoc,Prod.exists]
  constructor
  · rintro ⟨pay,⟨lay,ok,pre⟩,_,⟨prog,wr,ex,sz,witness⟩,eq,rfl,log⟩
    exact ⟨⟨pay,wr,prog,sz,ex⟩,lay,⟨ok,pre⟩,eq.symm,log.symm,witness⟩
  · rintro ⟨⟨pay,wr,prog,sz,ex⟩,lay,⟨ok,pre⟩,eq,log,witness⟩
    exact ⟨pay,⟨lay,ok,pre⟩,out,⟨prog,wr,ex,sz,witness⟩,eq.symm,rfl,log.symm⟩

def gate (p msg : Ptr) : SolanaM UInt64 := do
  let id ← loadU64 msg 8
  let path := id ^^^ 0x8000000000000000
  SolanaM.require ((← loadU8 p 17) == 0 && (path >>> 6) == (← loadU64 p 18)) 6021
  return id

theorem step {s : SvmState} {p msg : Ptr} {a : Raw} {id : UInt64}
    (im : BytesAt s p a.data) (len : a.data.length = 34)
    (data : BytesAt s (msg+8) (encode 8 id.toNat)) :
    gate p msg s = if valid a id then .ok id s else .err 6021 s := by
  have idx := read64 data 0 (by simp [width])
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by simp [width]),roundTrip 8 _ id.toNat_lt] at idx
  have up : s.readU8 (p+17) = byte a 17 := AccountImage.asByte im 17 (by omega)
  have base : (s.readU64 (p+18)).toNat = Wire.read a.data 18 8 := read64 im 18 (by omega)
  have check : ((id ^^^ 0x8000000000000000) >>> 6 == s.readU64 (p+18)) =
      (Wire.read a.data 18 8 == Registry.biased id.toNat / 64) := by
    rw [Bool.eq_iff_iff,beq_iff_eq,beq_iff_eq,← UInt64.toNat_inj,base,(RegisterProof.page im len id).1,eq_comm]
  simp only [gate,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,
    UInt64.toNat_inj.mp idx,up,check,SolanaM.require,valid]
  by_cases good : valid a id = true
  · unfold valid at good
    rw [ite_eq_left good,ite_eq_left good];rfl
  · unfold valid at good
    rw [ite_eq_right good,ite_eq_right good];rfl

abbrev pageTag : Ptr := 0x8340c5cf9cc3b1ee

def save (p d : Ptr) (b : UInt8) (id : UInt64) : SolanaM Unit := do
  Create.init d pageTag b
  let out := AccountView.dataPtr d
  memcpy (out+10) (p+10) 7
  storeU64 out 17 id
  storeU64 out 25 1

def finish (x : Slots) (b : UInt8) : SolanaM Unit := do
  let p := AccountView.dataPtr x.src
  let id ← gate p x.msg
  Register.mark p (id ^^^ 0x8000000000000000)
  save p x.dst b id
  Register.emitPage x.dst

theorem headerSize {a : Raw} (len : a.data.length = 34) (id : UInt64) :
    (header a id).length = 23 := by simp [header,field,len,width]

theorem size {a : Raw} (len : a.data.length = 34) (id : UInt64) (b : UInt8) :
    (record a id b).length = 4393 := by
  rw [record,List.length_append,List.length_append,headerSize len,Creation.zeros,List.length_replicate]
  rfl

theorem empty {a : Raw} (len : a.data.length = 34) (id : UInt64) (b : UInt8) :
    (record a id b).drop 33 = Creation.zeros 4360 := by
  rw [record,← List.append_assoc,List.drop_left' (by simp [headerSize len])]

theorem copied {a : Raw} (len : a.data.length = 34) (id : UInt64) (b : UInt8) :
    ((record a id b).drop 10).take 23 = header a id := by
  rw [record,List.drop_left' (by rfl),List.take_left' (headerSize len id)]

end Program.RegisterPage
