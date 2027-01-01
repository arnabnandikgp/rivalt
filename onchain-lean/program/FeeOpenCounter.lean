import FeeOpenRent
import ActivateCounter

namespace Program.FeeOpenCounter
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected cost created proposed permitted shard seeds)
open Governance (asBytes)
variable {a b d sys : Row} {rt : StartRule.Runtime} {msg : Bytes}
    {env : Governance.Env} {n : UInt8}

def counter (rt : StartRule.Runtime) (msg : Bytes) (b d : Row) (n : UInt8) : Raw :=
  {d.raw with account := {d.raw.account with program := rt.env.program}, data := created b.raw msg n}

theorem field (sel : selected msg) : (msg.drop 8).take 1 = [shard msg] := by
  have wide := sel.1
  rw [List.take_one,List.head?_drop,shard,List.getElem?_eq_getElem (by omega)]
  rfl

theorem layout (sel : selected msg) (b d : Row) (n : UInt8) (rt : StartRule.Runtime) :
    let f := counter rt msg b d n
    f.data.length = 59 ∧ f.data.take 8 = encode 8 0x1e6c9e98d01fc90f ∧
    byte f 8 = 7 ∧ byte f 9 = n ∧ byte f 10 = shard msg ∧
    key f 11 = b.raw.account.key ∧ word f 43 = 0 ∧ word f 51 = 0 := by
  let f := counter rt msg b d n
  have form : f.data = [15,201,31,208,152,158,108,30,7,n,shard msg] ++
      asBytes b.raw.account.key ++ List.replicate 16 0 := by
    change created b.raw msg n = _
    rw [created,field sel]
    rfl
  have suffix : f.data.drop 43 = List.replicate 16 0 := FeeOpenStored.zero sel n b
  have market : key f 11 = b.raw.account.key := by
    rw [key,Wire.read,form,List.append_assoc,
      List.drop_left' (show ([15,201,31,208,152,158,108,30,7,n,shard msg] : Bytes).length = 11 by rfl),
      List.take_left' (show (asBytes b.raw.account.key).length = 32 from width ..),
      asBytes,roundTrip _ _ b.raw.account.key.isLt]
    simp
  refine ⟨?_,?_,?_,?_,?_,market,?_,?_⟩
  · change f.data.length = 59
    rw [form,List.length_append,List.length_append,asBytes,width,List.length_replicate]
    rfl
  · change f.data.take 8 = _
    rw [form];rfl
  · change byte f 8 = 7
    rw [byte,Wire.read,form];rfl
  · change byte f 9 = n
    rw [byte,Wire.read,form]
    change UInt8.ofNat (n.toNat+256*0) = n
    simp
  · change byte f 10 = shard msg
    rw [byte,Wire.read,form]
    change UInt8.ofNat ((shard msg).toNat+256*0) = shard msg
    simp
  · change word f 43 = 0
    rw [word,Wire.read,suffix];rfl
  · change word f 51 = 0
    rw [word,Wire.read,show 51 = 43+8 by rfl,← List.drop_drop,suffix];rfl

/-- A successful preparation creates an acceptable activation witness
for exactly the signed shard. Both pending fields are empty. -/
theorem good (find : rt.find = env.derive) (id : env.runtime.clearing = rt.env.program)
    (req : proposed rt msg a b d sys = some n) (ok : permitted rt msg a b) :
    let f := counter rt msg b d n
    ActivateShards.Good env b.raw f ∧ byte f 10 = shard msg ∧
    word f 43 = 0 ∧ word f 51 = 0 := by
  obtain ⟨sel,_,_,fresh,derived⟩ := FeeOpenPlan.proposedIff.mp req
  obtain ⟨size,tag,ver,bump,number,market,total,fills⟩ := layout sel b d n rt
  let f := counter rt msg b d n
  have small : (byte f 10).toNat < 4 := by
    rw [number]
    exact UInt8.lt_iff_toNat_lt.mp ok.2.2.2
  refine ⟨(ActivateCounter.valid ..).mpr ⟨⟨⟨id.symm,fresh.2.2.2.1,size,tag,ver⟩,
    small,?_,market⟩,?_⟩,number,total,fills⟩
  · rw [total,fills];rfl
  · rw [ActivateCounterKey.seeds,number,bump,← find]
    rw [seeds,field sel] at derived
    exact derived

end Program.FeeOpenCounter
