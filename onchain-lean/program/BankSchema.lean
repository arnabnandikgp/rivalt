import BankAdminResult

namespace Program.BankSchema
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}

/-! Initialized fixtures bind owner program, discriminator, stored
address and bump. Version is a variable, including incorrect values. -/
structure Identified (e : Env) (a : Raw) (seeds : List Bytes) (tag : Ptr) : Prop where
  owner : a.account.program = e.runtime.clearing
  tagBytes : a.data.take 8 = encode 8 tag.toNat
  address : e.derive seeds = some (a.account.key,byte a 9)

def Error (op : SvmStep Unit) (code : Ptr) := ∃ post, op = .err code post

theorem before {f : SolanaM Unit} {k : Unit → SolanaM Unit}
    (bad : Error (f s) code) : Error ((f >>= k) s) code := by
  obtain ⟨v,step⟩ := bad
  exact ⟨v,by simp only [Bind.bind,SolanaM.bind,step]⟩

theorem later {f : SolanaM Unit} {k : Unit → SolanaM Unit}
    (ok : f s = .ok () t) (bad : Error (k () t) code) : Error ((f >>= k) s) code := by
  simp only [Bind.bind,SolanaM.bind,ok]
  exact bad

variable {seeds : List Bytes} {tag width : Ptr}

theorem valid (im : Image s p a) (size : a.data.length = width.toNat)
    (known : Identified e a seeds tag) (ver : byte a 8 = 7) : Header e a width tag :=
  ⟨known.owner,im.dataAccount,size,known.tagBytes,ver⟩

theorem record (im : Image s p a) (size : a.data.length = width.toNat)
    (known : Identified e a seeds tag) (ver : byte a 8 = 7) :
    GovernContract.Record e a seeds width.toNat (encode 8 tag.toNat) :=
  ⟨known.owner,im.dataAccount,size,known.tagBytes,ver,known.address⟩

theorem bad (im : Image s p a) (prog : Address.Stored s pid e.runtime.clearing)
    (size : a.data.length = width.toNat) (room : 9 ≤ a.data.length)
    (known : Identified e a seeds tag) (no : byte a 8 ≠ 7) (code : Ptr) :
    Govern.record p pid width tag code s = .err code s :=
  GovernInput.version (e := e) im prog width tag code size room known.owner known.tagBytes no

structure Base (e : Env) (g c d : Raw) : Prop where
  signer : g.signer = true
  config : Identified e c [[99,102,103]] 0x288348732b65272d
  governance : CashWire.key c 10 = g.account.key
  domain : Identified e d [[100,111,109,97,105,110],field d 10 2] 0x1b7329923fe7bfa7

structure Pair (e : Env) (d m u : Raw) : Prop where
  market : Identified e m [[109,97,114,107,101,116],field m 42 4] 0x9ac6e30037d5bedb
  state : Identified e u [[109,115,116,97,116,101],field m 42 4] 0xc2a4605fd77b7d00
  marketWrite : m.account.writable = true
  stateWrite : u.account.writable = true
  domain : CashWire.key m 10 = d.account.key
  parent : CashWire.key u 10 = m.account.key

end Program.BankSchema
