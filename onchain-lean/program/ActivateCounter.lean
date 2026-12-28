import ActivateCounterKey

namespace Program.ActivateCounter
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ActivateShards ActivateCounterKey

def inspect (mp acc pid : Ptr) : SolanaM UInt8 := do
  Govern.record acc pid 59 0x1e6c9e98d01fc90f 6013
  let a := AccountView.dataPtr acc
  let shard ← loadU8 a 10
  SolanaM.require (shard < 4 && Activate.consistent (← loadU64 a 43) (← loadU64 a 51)) 6013
  requireKeyEq (a+11) (AccountView.keyPtr mp) 6013
  return shard

def Valid (e : Env) (m f : Raw) :=
  GovernInput.Header e f 59 0x1e6c9e98d01fc90f ∧ (byte f 10).toNat < 4 ∧
    Activate.consistent (word f 43) (word f 51) = true ∧ key f 11 = m.account.key

theorem valid (e : Env) (m f : Raw) :
    Good e m f ↔ Valid e m f ∧ e.derive (seeds m f) = some (f.account.key,byte f 9) := by
  simp only [Good,Activation.counter,Bool.and_eq_true,GovernContract.record_iff,GovernContract.Record,
    Valid,GovernInput.Header,Activate.consistent,seeds,beq_iff_eq,decide_eq_true_eq,and_assoc]
  constructor
  · rintro ⟨i,pr,ex,sz,tag,ver,addr,key,_,n,b⟩
    exact ⟨pr,ex,sz,tag,ver,i,n,b,key,addr⟩
  · rintro ⟨pr,ex,sz,tag,ver,i,n,b,key,addr⟩
    exact ⟨i,pr,ex,sz,tag,ver,addr,key,trivial,n,b⟩

theorem parts (mp acc pid : Ptr) :
    Activate.counter mp acc pid = (do
      let shard ← inspect mp acc pid
      ActivateCounterKey.find mp acc pid
      return 1 <<< shard.toUInt64) := by
  simp only [inspect,ActivateCounterKey.find,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

variable {s t : SvmState} {mp acc pid : Ptr} {m f : Raw} {e : Env}

theorem ready (h : Linked s mp acc pid m f e) (shard : UInt8) (u : SvmState) :
    inspect mp acc pid s = .ok shard u ↔ Valid e m f ∧ byte f 10 = shard ∧ u = s := by
  have header (v : SvmState) := GovernInput.record (e := e) (t := v) h.image h.id 59
    0x1e6c9e98d01fc90f h.size (by rw [h.size];decide) 6013
  have link : readPubkey s (AccountView.dataPtr acc+11) = readPubkey s (AccountView.keyPtr mp) ↔
      key f 11 = m.account.key := GovernInput.linked h.image h.market 11 (by rw [h.size];decide)
  have num : s.mem (AccountView.dataPtr acc+10) = byte f 10 :=
    AccountImage.asByte h.image.bytes 10 (by rw [h.size];decide)
  have total : s.readU64 (AccountView.dataPtr acc+43) = word f 43 :=
    OwnerRead.wordAt h.image.bytes 43 (by rw [h.size];decide)
  have fills : s.readU64 (AccountView.dataPtr acc+51) = word f 51 :=
    OwnerRead.wordAt h.image.bytes 51 (by rw [h.size];decide)
  have small : byte f 10 < 4 ↔ (byte f 10).toNat < 4 := UInt8.lt_iff_toNat_lt
  simp only [inspect,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,pure_ok_iff]
  simp [header,link,num,total,fills,small,Valid,and_assoc]
  grind

theorem run (h : Linked s mp acc pid m f e) (v : UInt64) (u : SvmState) :
    Activate.counter mp acc pid s = .ok v u ↔
      Good e m f ∧ v = bit f ∧ search s mp acc pid = .ok 0 u := by
  rw [parts,valid]
  simp only [bind_ok_iff,OwnerContext.one,pure_ok_iff,ready h]
  constructor
  · rintro ⟨_,_,⟨pre,rfl,rfl⟩,z,call,val,eq⟩
    obtain ⟨key,step⟩ := (found h z).mp call
    subst z
    exact ⟨⟨pre,key⟩,val,step⟩
  · rintro ⟨⟨pre,key⟩,rfl,call⟩
    exact ⟨_,_,⟨pre,rfl,rfl⟩,_,(found h _).mpr ⟨key,call⟩,rfl,rfl⟩

theorem complete (h : Linked s mp acc pid m f e) (ok : Good e m f) :
    ∃ u, Activate.counter mp acc pid s = .ok (bit f) u := by
  obtain ⟨u,call⟩ := existsCall h ((valid ..).mp ok).2
  exact ⟨u,(run h _ _).mpr ⟨ok,rfl,call⟩⟩

theorem committed (h : Linked s mp acc pid m f e) {v : UInt64}
    (ok : Activate.counter mp acc pid s = .ok v t) :
    Good e m f ∧ v = bit f ∧ GovernInput.Frame s t 104 := by
  obtain ⟨good,eq,call⟩ := (run h _ _).mp ok
  exact ⟨good,eq,h.frame _ call⟩

end Program.ActivateCounter
